// CairoCanvas.swift — the canvas backend on Linux: Cairo draws what NitiDraw's Canvas describes, into an ARGB image,
// so the stage can be drawn and checked here without a Mac (frames against the web build's, by nitishot).

import CCairo
import NitiDraw

public final class CairoCanvas: Canvas {
  public let surface: OpaquePointer
  let cr: OpaquePointer

  public override init(width: Int, height: Int) {
    surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, Int32(max(1, width)), Int32(max(1, height)))
    cr = cairo_create(surface)
    super.init(width: width, height: height)
  }
  /// a canvas holding a PNG file (nil if it cannot be read)
  public init?(png path: String) {
    let s = cairo_image_surface_create_from_png(path)
    guard let s, cairo_surface_status(s) == CAIRO_STATUS_SUCCESS else { if let s { cairo_surface_destroy(s) }; return nil }
    surface = s
    cr = cairo_create(s)
    super.init(width: Int(cairo_image_surface_get_width(s)), height: Int(cairo_image_surface_get_height(s)))
  }
  deinit { cairo_destroy(cr); cairo_surface_destroy(surface) }

  public override func makeCanvas(_ w: Int, _ h: Int) -> Canvas { CairoCanvas(width: w, height: h) }

  public func writePNG(_ path: String) {
    cairo_surface_flush(surface)
    cairo_surface_write_to_png(surface, path)
  }

  /// the pixels as straight RGBA bytes, row by row
  public func rgba() -> [UInt8] {
    cairo_surface_flush(surface)
    let w = Int(cairo_image_surface_get_width(surface)), h = Int(cairo_image_surface_get_height(surface))
    let stride = Int(cairo_image_surface_get_stride(surface))
    guard let data = cairo_image_surface_get_data(surface) else { return [] }
    var out = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
      let row = data.advanced(by: y * stride).withMemoryRebound(to: UInt32.self, capacity: w) { $0 }
      for x in 0..<w {
        let v = row[x], a = Int(v >> 24), i = (y * w + x) * 4
        var r = Int((v >> 16) & 255), g = Int((v >> 8) & 255), b = Int(v & 255)
        if a > 0 && a < 255 { r = min(255, (r * 255 + a / 2) / a); g = min(255, (g * 255 + a / 2) / a); b = min(255, (b * 255 + a / 2) / a) }
        out[i] = UInt8(r); out[i + 1] = UInt8(g); out[i + 2] = UInt8(b); out[i + 3] = UInt8(a)
      }
    }
    return out
  }

  public override func putImageData(_ rgba: [UInt8], _ w: Int, _ h: Int, _ x: Int, _ y: Int) {
    cairo_surface_flush(surface)
    guard let data = cairo_image_surface_get_data(surface) else { return }
    let stride = Int(cairo_image_surface_get_stride(surface))
    for row in 0..<h {
      let Y = y + row
      if Y < 0 || Y >= height { continue }
      let line = data.advanced(by: Y * stride).withMemoryRebound(to: UInt32.self, capacity: width) { $0 }
      for col in 0..<w {
        let X = x + col
        if X < 0 || X >= width { continue }
        let i = (row * w + col) * 4
        let a = UInt32(rgba[i + 3])
        func pm(_ c: UInt8) -> UInt32 { (UInt32(c) * a + 127) / 255 }
        line[X] = (a << 24) | (pm(rgba[i]) << 16) | (pm(rgba[i + 1]) << 8) | pm(rgba[i + 2])
      }
    }
    cairo_surface_mark_dirty(surface)
  }

  // ---------- the backend ----------
  func replay(_ p: [Seg]) {
    cairo_identity_matrix(cr)
    cairo_new_path(cr)
    for s in p {
      switch s {
      case .move(let x, let y): cairo_move_to(cr, x, y)
      case .line(let x, let y): cairo_line_to(cr, x, y)
      case .cubic(let a, let b, let c, let d, let e, let f): cairo_curve_to(cr, a, b, c, d, e, f)
      case .close: cairo_close_path(cr)
      }
    }
  }
  func setUser(_ m: Affine) {
    var cm = cairo_matrix_t(xx: m.a, yx: m.b, xy: m.c, yy: m.d, x0: m.e, y0: m.f)
    cairo_set_matrix(cr, &cm)
  }
  func cop(_ c: Composite) -> cairo_operator_t {
    switch c {
    case .sourceOver: return CAIRO_OPERATOR_OVER
    case .sourceAtop: return CAIRO_OPERATOR_ATOP
    case .sourceIn: return CAIRO_OPERATOR_IN
    case .sourceOut: return CAIRO_OPERATOR_OUT
    case .destinationOver: return CAIRO_OPERATOR_DEST_OVER
    case .destinationIn: return CAIRO_OPERATOR_DEST_IN
    case .destinationOut: return CAIRO_OPERATOR_DEST_OUT
    case .destinationAtop: return CAIRO_OPERATOR_DEST_ATOP
    case .lighter: return CAIRO_OPERATOR_ADD
    case .copy: return CAIRO_OPERATOR_SOURCE
    case .xor: return CAIRO_OPERATOR_XOR
    case .multiply: return CAIRO_OPERATOR_MULTIPLY
    case .screen: return CAIRO_OPERATOR_SCREEN
    case .overlay: return CAIRO_OPERATOR_OVERLAY
    case .darken: return CAIRO_OPERATOR_DARKEN
    case .lighten: return CAIRO_OPERATOR_LIGHTEN
    }
  }
  /// set the paint as the source, in the user space now set; false if it paints nothing
  func setSource(_ p: Paint, _ alpha: Double) -> Bool {
    switch p {
    case .invalid: return false
    case .color(let c):
      cairo_set_source_rgba(cr, c.r, c.g, c.b, c.a * alpha)
      return true
    case .gradient(let g):
      if g.stops.isEmpty { return false }
      let pat: OpaquePointer?
      switch g.kind {
      case .linear(let x0, let y0, let x1, let y1):
        if x0 == x1 && y0 == y1 { return false }
        pat = cairo_pattern_create_linear(x0, y0, x1, y1)
      case .radial(let x0, let y0, let r0, let x1, let y1, let r1):
        if x0 == x1 && y0 == y1 && r0 == r1 { return false }
        pat = cairo_pattern_create_radial(x0, y0, r0, x1, y1, r1)
      }
      guard let pat else { return false }
      for s in g.stops { cairo_pattern_add_color_stop_rgba(pat, s.offset, s.color.r, s.color.g, s.color.b, s.color.a * alpha) }
      cairo_pattern_set_extend(pat, CAIRO_EXTEND_PAD)
      cairo_set_source(cr, pat)
      cairo_pattern_destroy(pat)
      return true
    }
  }

  public override func backendSave() { cairo_save(cr) }
  public override func backendRestore() { cairo_restore(cr) }

  public override func backendFill(_ p: [Seg], _ rule: FillRule, _ s: State) {
    guard s.ctm.invertible else { return }
    replay(p)
    cairo_set_fill_rule(cr, rule == .evenodd ? CAIRO_FILL_RULE_EVEN_ODD : CAIRO_FILL_RULE_WINDING)
    setUser(s.ctm)
    guard setSource(s.fill, s.alpha) else { cairo_new_path(cr); return }
    cairo_set_operator(cr, cop(s.op))
    cairo_fill(cr)
  }
  public override func backendStroke(_ p: [Seg], _ s: State) {
    guard s.ctm.invertible else { return }
    replay(p)
    setUser(s.ctm)
    cairo_set_line_width(cr, s.lineWidth)
    cairo_set_line_cap(cr, s.cap == .round ? CAIRO_LINE_CAP_ROUND : s.cap == .square ? CAIRO_LINE_CAP_SQUARE : CAIRO_LINE_CAP_BUTT)
    cairo_set_line_join(cr, s.join == .round ? CAIRO_LINE_JOIN_ROUND : s.join == .bevel ? CAIRO_LINE_JOIN_BEVEL : CAIRO_LINE_JOIN_MITER)
    cairo_set_miter_limit(cr, s.miter)
    if s.dash.isEmpty || s.dash.allSatisfy({ $0 == 0 }) { cairo_set_dash(cr, nil, 0, 0) }
    else { s.dash.withUnsafeBufferPointer { cairo_set_dash(cr, $0.baseAddress, Int32($0.count), s.dashOffset) } }
    guard setSource(s.stroke, s.alpha) else { cairo_new_path(cr); return }
    cairo_set_operator(cr, cop(s.op))
    cairo_stroke(cr)
  }
  public override func backendClip(_ p: [Seg], _ rule: FillRule) {
    replay(p)
    cairo_set_fill_rule(cr, rule == .evenodd ? CAIRO_FILL_RULE_EVEN_ODD : CAIRO_FILL_RULE_WINDING)
    cairo_clip(cr)
  }
  public override func backendClear(_ p: [Seg]) {
    replay(p)
    cairo_set_fill_rule(cr, CAIRO_FILL_RULE_WINDING)
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR)
    cairo_fill(cr)
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
  }
  public override func backendDrawImage(_ img: Canvas, _ sx: Double, _ sy: Double, _ sw: Double, _ sh: Double,
                                        _ dx: Double, _ dy: Double, _ dw: Double, _ dh: Double, _ s: State) {
    guard let src = img as? CairoCanvas, s.ctm.invertible else { return }
    cairo_surface_flush(src.surface)
    cairo_save(cr)
    setUser(s.ctm)
    cairo_new_path(cr)
    cairo_rectangle(cr, dx, dy, dw, dh)
    cairo_clip(cr)
    cairo_translate(cr, dx, dy)
    cairo_scale(cr, dw / sw, dh / sh)
    cairo_set_source_surface(cr, src.surface, -sx, -sy)
    if let pat = cairo_get_source(cr) {
      cairo_pattern_set_filter(pat, CAIRO_FILTER_BILINEAR)
      cairo_pattern_set_extend(pat, CAIRO_EXTEND_PAD)
    }
    cairo_set_operator(cr, cop(s.op))
    cairo_paint_with_alpha(cr, s.alpha)
    cairo_restore(cr)
  }
}
