// CGCanvas.swift — the canvas backend on Apple: Core Graphics draws what Canvas describes. Canvas space is the web's:
// pixels, origin at the top left, y down. A CGCanvas draws into its own bitmap (an offscreen canvas, a test), or into a
// context someone else owns (a view's), whose transform must then map canvas pixels to it.

#if canImport(CoreGraphics)
import CoreGraphics
import Foundation
#if canImport(ImageIO)
import ImageIO
#endif

public final class CGCanvas: Canvas {
  public let cg: CGContext
  /// the context's transform for canvas pixels (y down); paths are added under it
  let base: CGAffineTransform
  static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

  /// a bitmap canvas of w × h pixels (sRGB, premultiplied RGBA, rows from the top)
  public override init(width: Int, height: Int) {
    let w = max(1, width), h = max(1, height)
    cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGCanvas.srgb,
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    cg.translateBy(x: 0, y: CGFloat(h))
    cg.scaleBy(x: 1, y: -1)
    base = cg.ctm
    super.init(width: width, height: height)
  }
  /// a canvas over a context owned elsewhere (a view's), w × h canvas pixels, its current transform made for them
  public init(context: CGContext, width: Int, height: Int) {
    cg = context
    base = context.ctm
    super.init(width: width, height: height)
  }

  public override func makeCanvas(_ w: Int, _ h: Int) -> Canvas { CGCanvas(width: w, height: h) }

  /// what is drawn, as an image (a bitmap canvas only)
  public func image() -> CGImage? { cg.makeImage() }

  /// the pixels as straight RGBA bytes, row by row from the top (a bitmap canvas only)
  public func rgba() -> [UInt8] {
    guard let data = cg.data else { return [] }
    let w = cg.width, h = cg.height, stride = cg.bytesPerRow
    let p = data.bindMemory(to: UInt8.self, capacity: stride * h)
    var out = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      for x in 0..<w {
        let s = y * stride + x * 4, i = (y * w + x) * 4, a = Int(p[s + 3])
        for c in 0..<3 {
          let v = Int(p[s + c])
          out[i + c] = UInt8(a == 0 ? 0 : a == 255 ? v : min(255, (v * 255 + a / 2) / a))
        }
        out[i + 3] = UInt8(a)
      }
    }
    return out
  }

  public override func putImageData(_ rgba: [UInt8], _ w: Int, _ h: Int, _ x: Int, _ y: Int) {
    guard let data = cg.data else { return }
    let stride = cg.bytesPerRow, W = cg.width, H = cg.height
    let p = data.bindMemory(to: UInt8.self, capacity: stride * H)
    for row in 0..<h {
      let Y = y + row
      if Y < 0 || Y >= H { continue }
      for col in 0..<w {
        let X = x + col
        if X < 0 || X >= W { continue }
        let i = (row * w + col) * 4, s = Y * stride + X * 4, a = Int(rgba[i + 3])
        for c in 0..<3 { p[s + c] = UInt8((Int(rgba[i + c]) * a + 127) / 255) }
        p[s + 3] = UInt8(a)
      }
    }
  }

  #if canImport(ImageIO)
  /// a canvas holding a PNG file (nil if it cannot be read)
  public convenience init?(png path: String) {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    self.init(width: img.width, height: img.height)
    cg.saveGState()
    cg.concatenate(base.inverted())
    cg.setBlendMode(.copy)
    cg.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    cg.restoreGState()
  }
  public func writePNG(_ path: String) {
    guard let img = cg.makeImage(),
          let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)
    else { return }
    CGImageDestinationAddImage(dst, img, nil)
    CGImageDestinationFinalize(dst)
  }
  #endif

  // ---------- the backend ----------
  func path(_ p: [Seg], _ m: Affine? = nil) -> CGPath {
    let q = CGMutablePath()
    func pt(_ x: Double, _ y: Double) -> CGPoint {
      if let m { let r = m.apply(x, y); return CGPoint(x: r.x, y: r.y) }
      return CGPoint(x: x, y: y)
    }
    var open = false
    for s in p {
      switch s {
      case .move(let x, let y): q.move(to: pt(x, y)); open = true
      case .line(let x, let y): if open { q.addLine(to: pt(x, y)) }
      case .cubic(let a, let b, let c, let d, let e, let f): if open { q.addCurve(to: pt(e, f), control1: pt(a, b), control2: pt(c, d)) }
      case .close: if open { q.closeSubpath() }
      }
    }
    return q
  }
  func cgt(_ m: Affine) -> CGAffineTransform {
    CGAffineTransform(a: m.a, b: m.b, c: m.c, d: m.d, tx: m.e, ty: m.f)
  }
  func mode(_ c: Composite) -> CGBlendMode {
    switch c {
    case .sourceOver: return .normal
    case .sourceAtop: return .sourceAtop
    case .sourceIn: return .sourceIn
    case .sourceOut: return .sourceOut
    case .destinationOver: return .destinationOver
    case .destinationIn: return .destinationIn
    case .destinationOut: return .destinationOut
    case .destinationAtop: return .destinationAtop
    case .lighter: return .plusLighter
    case .copy: return .copy
    case .xor: return .xor
    case .multiply: return .multiply
    case .screen: return .screen
    case .overlay: return .overlay
    case .darken: return .darken
    case .lighten: return .lighten
    }
  }
  func color(_ c: RGBA, _ alpha: Double = 1) -> CGColor {
    let parts: [CGFloat] = [CGFloat(c.r), CGFloat(c.g), CGFloat(c.b), CGFloat(c.a * alpha)]
    return CGColor(colorSpace: CGCanvas.srgb, components: parts) ?? CGColor(gray: 0, alpha: 0)
  }
  /// draw a gradient over whatever is clipped now, in the user space now set
  func drawGradient(_ g: Gradient) {
    guard !g.stops.isEmpty else { return }
    let colors = g.stops.map { color($0.color) } as CFArray
    let locs = g.stops.map { CGFloat($0.offset) }
    guard let gr = CGGradient(colorsSpace: CGCanvas.srgb, colors: colors, locations: locs) else { return }
    let opts: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    switch g.kind {
    case .linear(let x0, let y0, let x1, let y1):
      if x0 == x1 && y0 == y1 { return }
      cg.drawLinearGradient(gr, start: CGPoint(x: x0, y: y0), end: CGPoint(x: x1, y: y1), options: opts)
    case .radial(let x0, let y0, let r0, let x1, let y1, let r1):
      if x0 == x1 && y0 == y1 && r0 == r1 { return }
      cg.drawRadialGradient(gr, startCenter: CGPoint(x: x0, y: y0), startRadius: r0, endCenter: CGPoint(x: x1, y: y1),
                            endRadius: r1, options: opts)
    }
  }

  public override func backendSave() { cg.saveGState() }
  public override func backendRestore() { cg.restoreGState() }

  public override func backendFill(_ p: [Seg], _ rule: FillRule, _ s: State) {
    guard s.ctm.invertible else { return }
    let r: CGPathFillRule = rule == .evenodd ? .evenOdd : .winding
    cg.saveGState()
    cg.setBlendMode(mode(s.op))
    cg.beginPath()
    cg.addPath(path(p))
    switch s.fill {
    case .invalid: break
    case .color(let c):
      cg.setFillColor(color(c, s.alpha))
      cg.fillPath(using: r)
    case .gradient(let g):
      cg.clip(using: r)
      cg.concatenate(cgt(s.ctm))
      cg.setAlpha(s.alpha)
      drawGradient(g)
    }
    cg.restoreGState()
    cg.beginPath()
  }
  public override func backendStroke(_ p: [Seg], _ s: State) {
    guard let inv = s.ctm.inverted() else { return }
    cg.saveGState()
    cg.setBlendMode(mode(s.op))
    cg.concatenate(cgt(s.ctm))
    cg.beginPath()
    cg.addPath(path(p, inv))
    cg.setLineWidth(s.lineWidth)
    cg.setLineCap(s.cap == .round ? .round : s.cap == .square ? .square : .butt)
    cg.setLineJoin(s.join == .round ? .round : s.join == .bevel ? .bevel : .miter)
    cg.setMiterLimit(s.miter)
    if s.dash.isEmpty || s.dash.allSatisfy({ $0 == 0 }) { cg.setLineDash(phase: 0, lengths: []) }
    else { cg.setLineDash(phase: s.dashOffset, lengths: s.dash.map { CGFloat($0) }) }
    switch s.stroke {
    case .invalid: break
    case .color(let c):
      cg.setStrokeColor(color(c, s.alpha))
      cg.strokePath()
    case .gradient(let g):
      cg.replacePathWithStrokedPath()
      cg.clip()
      cg.setAlpha(s.alpha)
      drawGradient(g)
    }
    cg.restoreGState()
  }
  public override func backendClip(_ p: [Seg], _ rule: FillRule) {
    cg.beginPath()
    cg.addPath(path(p))
    cg.clip(using: rule == .evenodd ? .evenOdd : .winding)
  }
  public override func backendClear(_ p: [Seg]) {
    cg.saveGState()
    cg.setBlendMode(.clear)
    cg.beginPath()
    cg.addPath(path(p))
    cg.fillPath()
    cg.restoreGState()
  }
  public override func backendDrawImage(_ img: Canvas, _ sx: Double, _ sy: Double, _ sw: Double, _ sh: Double,
                                        _ dx: Double, _ dy: Double, _ dw: Double, _ dh: Double, _ s: State) {
    guard let src = img as? CGCanvas, let im = src.image(), s.ctm.invertible else { return }
    cg.saveGState()
    cg.concatenate(cgt(s.ctm))
    cg.clip(to: CGRect(x: dx, y: dy, width: dw, height: dh))
    let kx = dw / sw, ky = dh / sh
    let r = CGRect(x: dx - sx * kx, y: dy - sy * ky, width: Double(src.width) * kx, height: Double(src.height) * ky)
    // an image is drawn with its first row at the bottom of its rectangle: turn it over inside the rectangle
    cg.translateBy(x: 0, y: r.minY + r.maxY)
    cg.scaleBy(x: 1, y: -1)
    cg.setAlpha(s.alpha)
    cg.setBlendMode(mode(s.op))
    cg.interpolationQuality = .medium
    cg.draw(im, in: r)
    cg.restoreGState()
  }
}
#endif
