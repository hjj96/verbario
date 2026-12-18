// Canvas.swift — a drawing surface with the semantics of a web canvas (CanvasRenderingContext2D), as ui.js uses it, so
// the drawing code ports line by line. Paths are kept here, in device space, with the canvas rules for arcs, arcTo,
// ellipses and curves (the way Chrome reads them); a backend only rasterizes: Core Graphics on Apple (CGCanvas), Cairo
// on Linux (NitiCairo), where frames are held to the web build's.

import Foundation

/// a canvas transform: x' = a x + c y + e, y' = b x + d y + f
public struct Affine: Equatable {
  public var a, b, c, d, e, f: Double
  public init(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double) {
    self.a = a; self.b = b; self.c = c; self.d = d; self.e = e; self.f = f
  }
  public static let identity = Affine(1, 0, 0, 1, 0, 0)
  /// self, then m inside it (canvas transform(): the new matrix is self × m)
  public func times(_ m: Affine) -> Affine {
    Affine(a * m.a + c * m.b, b * m.a + d * m.b, a * m.c + c * m.d, b * m.c + d * m.d,
           a * m.e + c * m.f + e, b * m.e + d * m.f + f)
  }
  @inline(__always) public func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
    (a * x + c * y + e, b * x + d * y + f)
  }
  public var determinant: Double { a * d - b * c }
  public var invertible: Bool { let q = determinant; return q != 0 && q.isFinite }
  public func inverted() -> Affine? {
    let q = determinant
    guard q != 0, q.isFinite else { return nil }
    return Affine(d / q, -b / q, -c / q, a / q, (c * f - d * e) / q, (b * e - a * f) / q)
  }
  var finite: Bool { a.isFinite && b.isFinite && c.isFinite && d.isFinite && e.isFinite && f.isFinite }
}

/// a straight (not premultiplied) colour, each part 0...1
public struct RGBA: Equatable {
  public var r, g, b, a: Double
  public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
  public static let transparent = RGBA(0, 0, 0, 0)
  public static let black = RGBA(0, 0, 0, 1)

  /// a CSS colour as ui.js writes them: #rgb, #rgba, #rrggbb, #rrggbbaa, rgb(), rgba() (numbers or percentages),
  /// 'transparent' and a few names; nil for anything else (a canvas then keeps its old style)
  public init?(css s0: String) {
    let s = s0.trimmingCharacters(in: .whitespaces).lowercased()
    if s.hasPrefix("#") {
      let h = Array(s.dropFirst())
      func hx(_ c: Character) -> Double? { c.hexDigitValue.map(Double.init) }
      var v: [Double] = []
      for c in h { guard let d = hx(c) else { return nil }; v.append(d) }
      switch v.count {
      case 3: self.init(v[0] * 17 / 255, v[1] * 17 / 255, v[2] * 17 / 255)
      case 4: self.init(v[0] * 17 / 255, v[1] * 17 / 255, v[2] * 17 / 255, v[3] * 17 / 255)
      case 6: self.init((v[0] * 16 + v[1]) / 255, (v[2] * 16 + v[3]) / 255, (v[4] * 16 + v[5]) / 255)
      case 8: self.init((v[0] * 16 + v[1]) / 255, (v[2] * 16 + v[3]) / 255, (v[4] * 16 + v[5]) / 255, (v[6] * 16 + v[7]) / 255)
      default: return nil
      }
      return
    }
    if let open = s.firstIndex(of: "("), s.hasSuffix(")") {
      let fn = s[..<open].trimmingCharacters(in: .whitespaces)
      guard fn == "rgb" || fn == "rgba" else { return nil }
      let body = s[s.index(after: open)..<s.index(before: s.endIndex)]
      let parts = body.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" }).map { String($0) }
      guard parts.count == 3 || parts.count == 4 else { return nil }
      func num(_ p: String, _ scale: Double) -> Double? {
        if p.hasSuffix("%") { return Double(p.dropLast()).map { $0 / 100 } }
        return Double(p).map { $0 / scale }
      }
      guard let r = num(parts[0], 255), let g = num(parts[1], 255), let b = num(parts[2], 255) else { return nil }
      var a = 1.0
      if parts.count == 4 { guard let q = num(parts[3], 1) else { return nil }; a = q }
      guard r.isFinite, g.isFinite, b.isFinite, a.isFinite else { return nil }
      func c(_ v: Double) -> Double { min(1, max(0, v)) }
      self.init(c(r), c(g), c(b), c(a))
      return
    }
    switch s {
    case "transparent": self.init(0, 0, 0, 0)
    case "black": self.init(0, 0, 0)
    case "white": self.init(1, 1, 1)
    case "red": self.init(1, 0, 0)
    default: return nil
    }
  }
}

/// a gradient made by createLinearGradient / createRadialGradient (in the user space of the fill that uses it)
public final class Gradient {
  public enum Kind {
    case linear(Double, Double, Double, Double)
    case radial(Double, Double, Double, Double, Double, Double)
  }
  public let kind: Kind
  public private(set) var stops: [(offset: Double, color: RGBA)] = []
  public init(_ kind: Kind) { self.kind = kind }
  /// as the canvas: an offset outside 0...1 or a colour that is not one is an error there, ignored here
  public func addColorStop(_ offset: Double, _ color: Paint) {
    guard offset >= 0, offset <= 1, case .color(let c) = color else { return }
    // stops keep their order; one at the same offset as another goes after it
    var i = stops.count
    while i > 0 && stops[i - 1].offset > offset { i -= 1 }
    stops.insert((offset, c), at: i)
  }
}

/// what fills or strokes: a colour (written as CSS, as ui.js does) or a gradient
public enum Paint: ExpressibleByStringLiteral, ExpressibleByStringInterpolation {
  case color(RGBA)
  case gradient(Gradient)
  /// a string that is no colour: assigning it changes nothing (as on a canvas)
  case invalid

  public init(stringLiteral s: String) { self = RGBA(css: s).map { .color($0) } ?? .invalid }
  public init(_ s: String) { self.init(stringLiteral: s) }
  public init(_ g: Gradient) { self = .gradient(g) }
}

public enum LineCap: String { case butt, round, square }
public enum LineJoin: String { case miter, round, bevel }
public enum FillRule { case nonzero, evenodd }
public enum Composite: String {
  case sourceOver = "source-over", sourceAtop = "source-atop", sourceIn = "source-in", sourceOut = "source-out"
  case destinationOver = "destination-over", destinationIn = "destination-in", destinationOut = "destination-out"
  case destinationAtop = "destination-atop", lighter, copy, xor, multiply, screen, overlay, darken, lighten
}

/// one piece of a path, in device space
public enum Seg {
  case move(Double, Double)
  case line(Double, Double)
  case cubic(Double, Double, Double, Double, Double, Double)
  case close
}

/// the canvas: its state and paths here, its pixels in a backend
open class Canvas {
  public let width: Int, height: Int

  /// the part of the canvas state that save() keeps (the clip is the backend's)
  public struct State {
    public var ctm = Affine.identity
    public var fill: Paint = .color(.black)
    public var stroke: Paint = .color(.black)
    public var lineWidth = 1.0
    public var cap = LineCap.butt
    public var join = LineJoin.miter
    public var miter = 10.0
    public var dash: [Double] = []
    public var dashOffset = 0.0
    public var alpha = 1.0
    public var op = Composite.sourceOver
  }
  var st = State()
  var stack: [State] = []
  public private(set) var path: [Seg] = []
  // the current point and the start of its subpath, in device space; after a close the next piece starts a new subpath
  var cur: (x: Double, y: Double)? = nil
  var start: (x: Double, y: Double) = (0, 0)
  var closed = false

  public init(width: Int, height: Int) { self.width = max(0, width); self.height = max(0, height) }

  // ---------- the state ----------
  public var fillStyle: Paint {
    get { st.fill }
    set { if case .invalid = newValue { return }; st.fill = newValue }
  }
  public var strokeStyle: Paint {
    get { st.stroke }
    set { if case .invalid = newValue { return }; st.stroke = newValue }
  }
  public var lineWidth: Double {
    get { st.lineWidth }
    set { if newValue.isFinite && newValue > 0 { st.lineWidth = newValue } }
  }
  public var lineCap: LineCap { get { st.cap } set { st.cap = newValue } }
  public var lineJoin: LineJoin { get { st.join } set { st.join = newValue } }
  public var miterLimit: Double {
    get { st.miter }
    set { if newValue.isFinite && newValue > 0 { st.miter = newValue } }
  }
  public var globalAlpha: Double {
    get { st.alpha }
    set { if newValue.isFinite && newValue >= 0 && newValue <= 1 { st.alpha = newValue } }
  }
  public var globalCompositeOperation: Composite { get { st.op } set { st.op = newValue } }
  /// a composite operation by its CSS name (an unknown one changes nothing)
  public func setComposite(_ name: String) { if let c = Composite(rawValue: name) { st.op = c } }
  public var lineDashOffset: Double {
    get { st.dashOffset }
    set { if newValue.isFinite { st.dashOffset = newValue } }
  }
  public func setLineDash(_ d: [Double]) {
    if d.contains(where: { !$0.isFinite || $0 < 0 }) { return }
    st.dash = d.count % 2 == 1 ? d + d : d
  }
  public func getLineDash() -> [Double] { st.dash }

  public func save() { stack.append(st); backendSave() }
  public func restore() {
    guard let s = stack.popLast() else { return }
    st = s
    backendRestore()
  }

  // ---------- the transform ----------
  public func setTransform(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double) {
    let m = Affine(a, b, c, d, e, f)
    if m.finite { st.ctm = m }
  }
  public func setTransform(_ m: Affine) { if m.finite { st.ctm = m } }
  public func resetTransform() { st.ctm = .identity }
  public func getTransform() -> Affine { st.ctm }
  public func transform(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double) {
    let m = Affine(a, b, c, d, e, f)
    if m.finite { st.ctm = st.ctm.times(m) }
  }
  public func translate(_ x: Double, _ y: Double) { if x.isFinite && y.isFinite { st.ctm = st.ctm.times(Affine(1, 0, 0, 1, x, y)) } }
  public func scale(_ x: Double, _ y: Double) { if x.isFinite && y.isFinite { st.ctm = st.ctm.times(Affine(x, 0, 0, y, 0, 0)) } }
  public func rotate(_ a: Double) {
    if !a.isFinite { return }
    let c = cos(a), s = sin(a)
    st.ctm = st.ctm.times(Affine(c, s, -s, c, 0, 0))
  }

  // ---------- the path ----------
  public func beginPath() { path.removeAll(keepingCapacity: true); cur = nil; closed = false }
  public func closePath() {
    guard cur != nil else { return }
    path.append(.close)
    cur = start
    closed = true
  }
  @inline(__always) func dev(_ x: Double, _ y: Double) -> (x: Double, y: Double) { st.ctm.apply(x, y) }
  func devMove(_ p: (x: Double, y: Double)) { path.append(.move(p.x, p.y)); cur = p; start = p; closed = false }
  func reopen() { if closed, let c = cur { devMove(c) } }
  func devLine(_ p: (x: Double, y: Double)) {
    if cur == nil { devMove(p); return }
    reopen()
    path.append(.line(p.x, p.y)); cur = p
  }
  func devCubic(_ c1: (x: Double, y: Double), _ c2: (x: Double, y: Double), _ p: (x: Double, y: Double)) {
    if cur == nil { devMove(c1) }
    reopen()
    path.append(.cubic(c1.x, c1.y, c2.x, c2.y, p.x, p.y)); cur = p
  }
  public func moveTo(_ x: Double, _ y: Double) {
    guard x.isFinite, y.isFinite else { return }
    devMove(dev(x, y))
  }
  public func lineTo(_ x: Double, _ y: Double) {
    guard x.isFinite, y.isFinite else { return }
    devLine(dev(x, y))
  }
  public func bezierCurveTo(_ c1x: Double, _ c1y: Double, _ c2x: Double, _ c2y: Double, _ x: Double, _ y: Double) {
    guard c1x.isFinite, c1y.isFinite, c2x.isFinite, c2y.isFinite, x.isFinite, y.isFinite else { return }
    if cur == nil { devMove(dev(c1x, c1y)) }
    devCubic(dev(c1x, c1y), dev(c2x, c2y), dev(x, y))
  }
  public func quadraticCurveTo(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) {
    guard cx.isFinite, cy.isFinite, x.isFinite, y.isFinite else { return }
    if cur == nil { devMove(dev(cx, cy)) }
    let p0 = cur!, c = dev(cx, cy), p = dev(x, y)
    devCubic((p0.x + 2.0 / 3 * (c.x - p0.x), p0.y + 2.0 / 3 * (c.y - p0.y)),
             (p.x + 2.0 / 3 * (c.x - p.x), p.y + 2.0 / 3 * (c.y - p.y)), p)
  }
  public func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    guard x.isFinite, y.isFinite, w.isFinite, h.isFinite else { return }
    devMove(dev(x, y)); devLine(dev(x + w, y)); devLine(dev(x + w, y + h)); devLine(dev(x, y + h))
    path.append(.close)
    devMove(dev(x, y))
    // a lone move ends the path in a canvas as here; a backend skips a move that nothing follows
  }

  /// the canvas rule for where an arc ends (as Blink: the start into [0, 2π), the end adjusted to the direction)
  public static func arcAngles(_ a0: Double, _ a1: Double, _ ccw: Bool) -> (Double, Double) {
    let tau = 2 * Double.pi
    var s = fmod(a0, tau)
    if s < 0 { s += tau }
    var e = a1 + (s - a0)
    if !ccw && e - s >= tau { e = s + tau }
    else if ccw && s - e >= tau { e = s - tau }
    else if !ccw && s > e { e = s + (tau - fmod(s - e, tau)) }
    else if ccw && s < e { e = s - (tau - fmod(e - s, tau)) }
    return (s, e)
  }
  /// an arc of the unit circle from s to e, through the matrix m, joined to the path by a line
  func unitArc(_ m: Affine, _ s: Double, _ e: Double) {
    let sweep = e - s
    let p0 = m.apply(cos(s), sin(s))
    devLine(p0)
    if sweep == 0 { return }
    let n = max(1, Int((abs(sweep) / (Double.pi / 2) - 1e-9).rounded(.up)))
    let d = sweep / Double(n), k = 4.0 / 3.0 * tan(d / 4)
    var a = s
    for _ in 0..<n {
      let b = a + d
      let ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b)
      devCubic(m.apply(ca - k * sa, sa + k * ca), m.apply(cb + k * sb, sb - k * cb), m.apply(cb, sb))
      a = b
    }
  }
  public func arc(_ x: Double, _ y: Double, _ r: Double, _ a0: Double, _ a1: Double, _ ccw: Bool = false) {
    guard x.isFinite, y.isFinite, r.isFinite, a0.isFinite, a1.isFinite, r >= 0 else { return }
    let (s, e) = Canvas.arcAngles(a0, a1, ccw)
    unitArc(st.ctm.times(Affine(r, 0, 0, r, x, y)), s, e)
  }
  public func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ rot: Double, _ a0: Double, _ a1: Double,
                      _ ccw: Bool = false) {
    guard x.isFinite, y.isFinite, rx.isFinite, ry.isFinite, rot.isFinite, a0.isFinite, a1.isFinite, rx >= 0, ry >= 0 else { return }
    let (s, e) = Canvas.arcAngles(a0, a1, ccw)
    let c = cos(rot), sn = sin(rot)
    unitArc(st.ctm.times(Affine(c * rx, sn * rx, -sn * ry, c * ry, x, y)), s, e)
  }
  /// the canvas arcTo: a line toward (x1, y1) that bends into the circle of radius r touching both lines
  public func arcTo(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ r: Double) {
    guard x1.isFinite, y1.isFinite, x2.isFinite, y2.isFinite, r.isFinite, r >= 0 else { return }
    if cur == nil { moveTo(x1, y1) }
    guard let inv = st.ctm.inverted() else { return }
    let p0 = inv.apply(cur!.x, cur!.y)
    let (x0, y0) = (p0.x, p0.y)
    if (x0 == x1 && y0 == y1) || (x1 == x2 && y1 == y2) || r == 0 { lineTo(x1, y1); return }
    let ax = x0 - x1, ay = y0 - y1, bx = x2 - x1, by = y2 - y1
    let la = (ax * ax + ay * ay).squareRoot(), lb = (bx * bx + by * by).squareRoot()
    let cross = ax * by - ay * bx
    if abs(cross) < 1e-12 * la * lb { lineTo(x1, y1); return }
    let ux = ax / la, uy = ay / la, vx = bx / lb, vy = by / lb
    let cosT = max(-1, min(1, ux * vx + uy * vy)), theta = acos(cosT)
    let dist = r / tan(theta / 2)
    let t1 = (x1 + ux * dist, y1 + uy * dist), t2 = (x1 + vx * dist, y1 + vy * dist)
    // the centre: along the bisector, r / sin(θ/2) from the corner
    var bxs = ux + vx, bys = uy + vy
    let bl = (bxs * bxs + bys * bys).squareRoot()
    bxs /= bl; bys /= bl
    let h = r / sin(theta / 2), cx = x1 + bxs * h, cy = y1 + bys * h
    let s = atan2(t1.1 - cy, t1.0 - cx), e = atan2(t2.1 - cy, t2.0 - cx)
    // turning from the first line into the second: clockwise on screen when the cross product is negative
    lineTo(t1.0, t1.1)
    arc(cx, cy, r, s, e, cross > 0)
  }

  // ---------- drawing ----------
  public func fill(_ rule: FillRule = .nonzero) {
    if path.isEmpty || st.alpha == 0 { return }
    backendFill(path, rule, st)
  }
  public func stroke() {
    if path.isEmpty || st.alpha == 0 || !st.ctm.invertible { return }
    backendStroke(path, st)
  }
  public func clip(_ rule: FillRule = .nonzero) { backendClip(path, rule) }
  public func fillRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    guard x.isFinite, y.isFinite, w.isFinite, h.isFinite, w != 0, h != 0, st.alpha > 0 else { return }
    backendFill(rectPath(x, y, w, h), .nonzero, st)
  }
  public func strokeRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    guard x.isFinite, y.isFinite, w.isFinite, h.isFinite, st.alpha > 0, st.ctm.invertible else { return }
    backendStroke(rectPath(x, y, w, h), st)
  }
  public func clearRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    guard x.isFinite, y.isFinite, w.isFinite, h.isFinite else { return }
    backendClear(rectPath(x, y, w, h))
  }
  func rectPath(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [Seg] {
    let a = dev(x, y), b = dev(x + w, y), c = dev(x + w, y + h), d = dev(x, y + h)
    return [.move(a.x, a.y), .line(b.x, b.y), .line(c.x, c.y), .line(d.x, d.y), .close]
  }
  public func drawImage(_ img: Canvas, _ dx: Double, _ dy: Double) {
    drawImage(img, 0, 0, Double(img.width), Double(img.height), dx, dy, Double(img.width), Double(img.height))
  }
  public func drawImage(_ img: Canvas, _ dx: Double, _ dy: Double, _ dw: Double, _ dh: Double) {
    drawImage(img, 0, 0, Double(img.width), Double(img.height), dx, dy, dw, dh)
  }
  public func drawImage(_ img: Canvas, _ sx: Double, _ sy: Double, _ sw: Double, _ sh: Double,
                        _ dx: Double, _ dy: Double, _ dw: Double, _ dh: Double) {
    guard img.width > 0, img.height > 0, sw != 0, sh != 0, dw != 0, dh != 0, st.alpha > 0 else { return }
    guard [sx, sy, sw, sh, dx, dy, dw, dh].allSatisfy({ $0.isFinite }) else { return }
    backendDrawImage(img, sx, sy, sw, sh, dx, dy, dw, dh, st)
  }
  public func createLinearGradient(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Gradient {
    Gradient(.linear(x0, y0, x1, y1))
  }
  public func createRadialGradient(_ x0: Double, _ y0: Double, _ r0: Double, _ x1: Double, _ y1: Double, _ r1: Double) -> Gradient {
    Gradient(.radial(x0, y0, r0, x1, y1, r1))
  }
  /// a canvas of the same kind, to draw into and then onto this one (document.createElement('canvas'))
  open func makeCanvas(_ w: Int, _ h: Int) -> Canvas { fatalError("makeCanvas: no backend") }
  /// putImageData: straight RGBA bytes, row by row, w × h of them at (x, y) in pixels (no transform, no blending)
  open func putImageData(_ rgba: [UInt8], _ w: Int, _ h: Int, _ x: Int, _ y: Int) {}

  // ---------- what a backend does ----------
  open func backendSave() {}
  open func backendRestore() {}
  /// fill a device-space path with s.fill, s.alpha and s.op (s.ctm: the user space of a gradient)
  open func backendFill(_ p: [Seg], _ rule: FillRule, _ s: State) {}
  /// stroke a device-space path with the pen of s, in the user space s.ctm
  open func backendStroke(_ p: [Seg], _ s: State) {}
  open func backendClip(_ p: [Seg], _ rule: FillRule) {}
  open func backendClear(_ p: [Seg]) {}
  open func backendDrawImage(_ img: Canvas, _ sx: Double, _ sy: Double, _ sw: Double, _ sh: Double,
                             _ dx: Double, _ dy: Double, _ dw: Double, _ dh: Double, _ s: State) {}
}
