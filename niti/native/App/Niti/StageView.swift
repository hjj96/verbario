// StageView.swift — the stage on the screen: a view the size of the window whose layer shows the stage's canvas, a
// frame of the play for each frame of the display (as requestAnimationFrame), and the fingers on it passed to the
// stage as pointer events (each touch its own id; its moves with every point the touch went through since the last).

import NitiDraw
import NitiStage
import QuartzCore
import SwiftUI
import UIKit

final class StageCanvasView: UIView {
  let game: Game
  private var link: CADisplayLink? = nil
  private var ids: [ObjectIdentifier: Int] = [:]
  private var nextId = 1

  init(game: Game) {
    self.game = game
    super.init(frame: .zero)
    backgroundColor = .clear
    isOpaque = false
    isMultipleTouchEnabled = true
    layer.contentsGravity = .resize
    layer.magnificationFilter = .linear
    layer.minificationFilter = .linear
  }
  required init?(coder: NSCoder) { fatalError("not from a storyboard") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      if link == nil {
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
      }
    } else {
      link?.invalidate()
      link = nil
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if let w = window { game.setSafe(w.safeAreaInsets) }
    game.resize(bounds.size, traitCollection.displayScale)
  }
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    if let w = window { game.setSafe(w.safeAreaInsets) }
  }

  @objc private func tick(_ l: CADisplayLink) {
    let t0 = CACurrentMediaTime(), ms = l.timestamp * 1000
    game.frame(ms)
    if let c = game.stage.canvas as? CGCanvas, let img = c.image() {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer.contents = img
      CATransaction.commit()
    }
    game.demo.measured(CACurrentMediaTime() - t0, ms)
  }

  // ---------- the fingers ----------
  private func point(_ t: UITouch) -> (x: Double, y: Double) {
    let p = t.location(in: self)
    return (Double(p.x), Double(p.y))
  }
  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for t in touches {
      let id = nextId
      nextId += 1
      ids[ObjectIdentifier(t)] = id
      let p = point(t)
      game.stage.pointerDown(id, p.x, p.y)
    }
  }
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    for t in touches {
      guard let id = ids[ObjectIdentifier(t)] else { continue }
      let all = event?.coalescedTouches(for: t) ?? [t]
      game.stage.pointerMove(id, (all.isEmpty ? [t] : all).map { point($0) })
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
  private func lift(_ touches: Set<UITouch>) {
    for t in touches {
      guard let id = ids.removeValue(forKey: ObjectIdentifier(t)) else { continue }
      game.stage.pointerUp(id)
    }
  }
}

struct StageView: UIViewRepresentable {
  let game: Game
  func makeUIView(context: Context) -> StageCanvasView { StageCanvasView(game: game) }
  func updateUIView(_ view: StageCanvasView, context: Context) {}
}
