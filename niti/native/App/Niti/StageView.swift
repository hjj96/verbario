// StageView.swift — the stage on the screen: a view the size of the window, a frame of the play for each frame of the
// display (as requestAnimationFrame), and the fingers on it passed to the stage as pointer events (each touch its own
// id; its moves with every point the touch went through since the last). Its layer is Metal's: the back of the stage
// under the stage's canvas and the house curtain over it, as the web page stacks its canvases (NitiMetal). Without
// Metal (or with -NitiFlat YES) the layer shows the canvas alone, and the stage draws its back and curtain on it.

import Metal
import NitiDraw
import NitiMetal
import NitiStage
import QuartzCore
import SwiftUI
import UIKit

final class StageCanvasView: UIView {
  /// the GPU's part of the picture, made once for the app (its shaders compiled); nil without Metal
  static let gpu: StageRenderer? = StageRenderer.make()
  override class var layerClass: AnyClass { gpu != nil ? CAMetalLayer.self : CALayer.self }

  let game: Game
  private var link: CADisplayLink? = nil
  private var ids: [ObjectIdentifier: Int] = [:]
  private var nextId = 1
  /// the stage's frame last shown
  private var shown = -1

  init(game: Game) {
    self.game = game
    super.init(frame: .zero)
    isMultipleTouchEnabled = true
    layer.contentsGravity = .resize
    layer.magnificationFilter = .linear
    layer.minificationFilter = .linear
    if let r = StageCanvasView.gpu, let ml = layer as? CAMetalLayer {
      ml.device = r.device
      ml.pixelFormat = r.format
      // the page's colours: blended as the browser blends its canvases, in sRGB as they are
      ml.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
      ml.framebufferOnly = true
      backgroundColor = .black
      isOpaque = true
      game.stage.bg = !game.demo.flat
    } else {
      backgroundColor = .clear
      isOpaque = false
    }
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
    let safe = window?.safeAreaInsets ?? safeAreaInsets
    game.setSafe(safe)
    game.resize(bounds.size, traitCollection.displayScale, safe)
  }
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    setNeedsLayout()
  }

  @objc private func tick(_ l: CADisplayLink) {
    let t0 = CACurrentMediaTime(), ms = l.timestamp * 1000
    game.frame(ms)
    let st = game.stage
    // a new frame of the stage, if it drew one (not while the programme covers it), and never from the background,
    // where the GPU is not the app's
    if st.drawn != shown, UIApplication.shared.applicationState != .background, let c = st.canvas as? CGCanvas {
      shown = st.drawn
      if let r = StageCanvasView.gpu, let ml = layer as? CAMetalLayer {
        r.draw(c, back: st.back, curtain: st.curtain, on: ml)
      } else if let img = c.image() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = img
        CATransaction.commit()
      }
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
