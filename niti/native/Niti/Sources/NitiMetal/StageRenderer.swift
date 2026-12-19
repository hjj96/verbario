// StageRenderer.swift — the stage on the GPU, as the web page stacks its canvases: the back of the stage (ui.js
// drawBackGL, its own WebGL canvas under the play), the stage's canvas over it (premultiplied, as the browser lays a 2D
// canvas), and the house curtain over both (ui.js drawDrapeGL, a WebGL canvas above the stage and under the page).
// The stage (NitiStage) works out what each shader is given for a frame (Back, Curtain); this draws them with Metal.
//
// A frame: the stage's pixels and the map of the shadows go up to the GPU (through buffers, three of each, one for
// each frame in flight), the back is drawn (at the screen's pixels, or at its own and stretched, as the browser
// stretches a smaller canvas, when the stage draws it with fewer pixels because frames come slowly), the canvas is laid
// over it and the curtain over that. The screen's pixels are the canvas's: the stage keeps to two per point, as the
// web does, and the layer is stretched to the screen.

#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import NitiDraw
import NitiStage
import QuartzCore

public final class StageRenderer {
  public let device: MTLDevice
  /// the pixels the renderer draws (the layer's)
  public let format: MTLPixelFormat
  let queue: MTLCommandQueue
  let backPipe: MTLRenderPipelineState, drapePipe: MTLRenderPipelineState
  /// a picture over the screen: as it is (a back drawn with fewer pixels), or laid over what is there (the canvas)
  let flatPipe: MTLRenderPipelineState, overPipe: MTLRenderPipelineState
  let linear: MTLSamplerState

  /// what the CPU writes for a frame while the GPU may still be drawing an earlier one
  final class Slot {
    var stage: MTLBuffer? = nil, mask: MTLBuffer? = nil, verts: MTLBuffer? = nil
  }
  private let slots = [Slot(), Slot(), Slot()]
  private var next = 0
  private let inFlight = DispatchSemaphore(value: 3)
  /// on the GPU: the stage's pixels, the map of the shadows, the back when it has fewer pixels than the screen
  private var stageTex: MTLTexture? = nil, maskTex: MTLTexture? = nil, backTex: MTLTexture? = nil

  /// the renderer on this device; throws if the shaders do not compile (the error has Metal's words)
  public init(device: MTLDevice, format: MTLPixelFormat = .bgra8Unorm) throws {
    self.device = device
    self.format = format
    guard let q = device.makeCommandQueue() else { throw Failure("no command queue") }
    queue = q
    let opts = MTLCompileOptions()
    // as WebGL's highp: no unsafe reordering, and sin, pow, exp as precise as the GPU has them
    if #available(iOS 18.0, macOS 15.0, *) {
      opts.mathMode = .safe
      opts.mathFloatingPointFunctions = .precise
    } else {
      opts.fastMathEnabled = false
    }
    let lib = try device.makeLibrary(source: SHADERS, options: opts)
    func pipe(_ vs: String, _ fs: String, over: Bool) throws -> MTLRenderPipelineState {
      let d = MTLRenderPipelineDescriptor()
      guard let v = lib.makeFunction(name: vs), let f = lib.makeFunction(name: fs) else { throw Failure("no shader " + vs + " / " + fs) }
      d.vertexFunction = v
      d.fragmentFunction = f
      let c = d.colorAttachments[0]!
      c.pixelFormat = format
      if over {
        // premultiplied: what is drawn, and what was there as much as it lets through (gl.blendFunc(ONE, ONE_MINUS_SRC_ALPHA))
        c.isBlendingEnabled = true
        c.rgbBlendOperation = .add; c.alphaBlendOperation = .add
        c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one
        c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
      }
      return try device.makeRenderPipelineState(descriptor: d)
    }
    backPipe = try pipe("full_vs", "back_fs", over: false)
    drapePipe = try pipe("drape_vs", "drape_fs", over: true)
    flatPipe = try pipe("full_vs", "picture_fs", over: false)
    overPipe = try pipe("full_vs", "picture_fs", over: true)
    let s = MTLSamplerDescriptor()
    s.minFilter = .linear; s.magFilter = .linear; s.mipFilter = .notMipmapped
    s.sAddressMode = .clampToEdge; s.tAddressMode = .clampToEdge
    guard let smp = device.makeSamplerState(descriptor: s) else { throw Failure("no sampler") }
    linear = smp
  }
  /// the renderer for the app, on the system's GPU; nil (and why, on stderr) without one or if the shaders fail
  public static func make() -> StageRenderer? {
    guard let d = MTLCreateSystemDefaultDevice() else { complain("no Metal device"); return nil }
    do { return try StageRenderer(device: d) } catch { complain("the shaders do not compile: \(error)"); return nil }
  }
  static func complain(_ s: String) { FileHandle.standardError.write(Data(("StageRenderer: " + s + "\n").utf8)) }
  public struct Failure: Error, CustomStringConvertible {
    public let description: String
    init(_ s: String) { description = s }
  }

  // ---------- a frame on the screen ----------
  /// the stage's frame on the layer: the back under its canvas (none: black), the curtain over it (none: not on).
  /// The layer's pixels are made the canvas's
  public func draw(_ canvas: CGCanvas, back: Back?, curtain: Curtain?, on layer: CAMetalLayer) {
    let W = canvas.width, H = canvas.height
    let size = CGSize(width: W, height: H)
    if layer.drawableSize != size { layer.drawableSize = size }
    inFlight.wait()
    let slot = slots[next]
    next = (next + 1) % slots.count
    guard let cb = queue.makeCommandBuffer() else { inFlight.signal(); return }
    let done = inFlight
    cb.addCompletedHandler { _ in done.signal() }
    let ok = upload(canvas, slot, cb, back: back)
    let low = ok ? drawLowBack(back, W, H, cb) : false
    guard ok, let drawable = layer.nextDrawable() else { cb.commit(); return }
    let rp = MTLRenderPassDescriptor()
    rp.colorAttachments[0].texture = drawable.texture
    rp.colorAttachments[0].loadAction = .clear
    rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    rp.colorAttachments[0].storeAction = .store
    guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { cb.commit(); return }
    if let b = back {
      if low, let t = backTex { picture(enc, t, W, H, over: false) } else { encodeBack(enc, b, W, H) }
    }
    if let t = stageTex { picture(enc, t, W, H, over: true) }
    if let c = curtain { encodeCurtain(enc, c, slot, W, H) }
    enc.endEncoding()
    cb.present(drawable)
    cb.commit()
  }

  /// the stage's pixels and the map of the shadows, from the CPU's memory to the GPU's (false: nothing to draw)
  private func upload(_ canvas: CGCanvas, _ slot: Slot, _ cb: MTLCommandBuffer, back: Back?) -> Bool {
    guard let blit = cb.makeBlitCommandEncoder() else { return false }
    defer { blit.endEncoding() }
    guard copy(canvas, &slot.stage, &stageTex, blit) != nil else { return false }
    if let m = back?.mask as? CGCanvas { _ = copy(m, &slot.mask, &maskTex, blit) }
    return true
  }
  /// a canvas's pixels into a texture of its size, through a buffer the GPU reads when it gets to it
  private func copy(_ cv: CGCanvas, _ buf: inout MTLBuffer?, _ tex: inout MTLTexture?, _ blit: MTLBlitCommandEncoder) -> MTLTexture? {
    let cg = cv.cg
    guard let data = cg.data else { return nil }
    let w = cg.width, h = cg.height, row = cg.bytesPerRow, n = row * h
    if buf == nil || buf!.length < n { buf = device.makeBuffer(length: n, options: .storageModeShared) }
    if tex == nil || tex!.width != w || tex!.height != h {
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
      d.usage = .shaderRead
      d.storageMode = .private
      tex = device.makeTexture(descriptor: d)
    }
    guard let b = buf, let t = tex else { return nil }
    memcpy(b.contents(), data, n)
    blit.copy(from: b, sourceOffset: 0, sourceBytesPerRow: row, sourceBytesPerImage: n, sourceSize: MTLSize(width: w, height: h, depth: 1),
              to: t, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
    return t
  }
  /// a back with fewer pixels than the screen is drawn at its own size first (true), to be stretched over the screen
  private func drawLowBack(_ back: Back?, _ W: Int, _ H: Int, _ cb: MTLCommandBuffer) -> Bool {
    guard let b = back, b.w != W || b.h != H else { return false }
    guard let t = target(&backTex, b.w, b.h) else { return false }
    let rp = MTLRenderPassDescriptor()
    rp.colorAttachments[0].texture = t
    rp.colorAttachments[0].loadAction = .dontCare
    rp.colorAttachments[0].storeAction = .store
    guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return false }
    encodeBack(enc, b, b.w, b.h)
    enc.endEncoding()
    return true
  }
  /// a texture to draw into (and read from), of the renderer's pixels, made anew when its size changes
  private func target(_ tex: inout MTLTexture?, _ w: Int, _ h: Int) -> MTLTexture? {
    if tex == nil || tex!.width != w || tex!.height != h {
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, w), height: max(1, h), mipmapped: false)
      d.usage = [.renderTarget, .shaderRead]
      d.storageMode = .private
      tex = device.makeTexture(descriptor: d)
    }
    return tex
  }

  // ---------- the three layers ----------
  /// a picture stretched over the target (W × H pixels)
  private func picture(_ enc: MTLRenderCommandEncoder, _ t: MTLTexture, _ W: Int, _ H: Int, over: Bool) {
    var k: [Float] = [1 / Float(W), 1 / Float(H), 0, 0]
    enc.setRenderPipelineState(over ? overPipe : flatPipe)
    enc.setFragmentBytes(&k, length: 16, index: 0)
    enc.setFragmentTexture(t, index: 0)
    enc.setFragmentSamplerState(linear, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
  }
  /// the back over the whole target (W × H pixels)
  private func encodeBack(_ enc: MTLRenderCommandEncoder, _ b: Back, _ W: Int, _ H: Int) {
    guard let m = maskTex else { return }
    var u = StageRenderer.uniforms(b, W, H)
    enc.setRenderPipelineState(backPipe)
    enc.setFragmentBytes(&u, length: u.count * 4, index: 0)
    enc.setFragmentTexture(m, index: 0)
    enc.setFragmentSamplerState(linear, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
  }
  /// what BACK_FS is given, packed as BackU (24 float4s). The back is drawn at the target's pixels, whatever its own:
  /// its pixels per CSS px are the target's (a smaller web canvas is stretched the same way)
  static func uniforms(_ b: Back, _ W: Int, _ H: Int) -> [Float] {
    var u = [Float](repeating: 0, count: 96)
    func put(_ i: Int, _ a: [Double]) { for (j, v) in a.prefix(4).enumerated() { u[i * 4 + j] = Float(v) } }
    func lights(_ at: Int, _ a: [Double], _ most: Int) -> Int {
      let n = min(most, a.count / 4)
      for i in 0..<n { put(at + i, Array(a[(i * 4)..<(i * 4 + 4)])) }
      return n
    }
    put(0, b.view); put(1, b.mood); put(2, b.doorCol); put(3, b.k)
    let ns = lights(4, b.spots, 4), nd = lights(8, b.doors, 4), nk = lights(16, b.darks, 3)
    _ = lights(12, b.doorsB, 4)
    let px = Double(W) * b.px / Double(max(1, b.w))
    put(19, [Double(W), Double(H), b.ox, b.oy])
    put(20, [b.cox, b.coy, b.shKx, b.shKy])
    put(21, [b.shTx, b.shTy, px, b.sc])
    put(22, [b.t, b.bar, Double(ns), Double(nd)])
    put(23, [Double(nk), b.topCss, 0, 0])
    return u
  }
  /// the curtain's two halves over the target (W × H pixels), from the slot's buffer
  private func encodeCurtain(_ enc: MTLRenderCommandEncoder, _ c: Curtain, _ slot: Slot, _ W: Int, _ H: Int) {
    // each half's corners at an offset a vertex buffer may take
    func at(_ n: Int) -> Int { (n + 255) & ~255 }
    let total = c.halves.reduce(0) { $0 + at($1.verts.count * 4) }
    if total == 0 { return }
    if slot.verts == nil || slot.verts!.length < total { slot.verts = device.makeBuffer(length: total + total / 2, options: .storageModeShared) }
    guard let buf = slot.verts else { return }
    enc.setRenderPipelineState(drapePipe)
    let px = Double(W) / c.viewW
    var off = 0
    for h in c.halves where !h.verts.isEmpty {
      _ = h.verts.withUnsafeBytes { memcpy(buf.contents() + off, $0.baseAddress!, $0.count) }
      var u: [Float] = [Float(c.viewW), Float(c.viewH), Float(h.mir), Float(h.seed),
                        Float(c.lit), Float(px), Float(c.t), Float(h.waves), Float(W), Float(H), 0, 0]
      enc.setVertexBuffer(buf, offset: off, index: 0)
      enc.setVertexBytes(&u, length: u.count * 4, index: 1)
      enc.setFragmentBytes(&u, length: u.count * 4, index: 0)
      enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: h.verts.count / 6)
      off += at(h.verts.count * 4)
    }
  }

  // ---------- pictures for the tests ----------
  /// the back alone, as the web's canvas for it has it: RGBA bytes, rows from the top, b.w × b.h (the map of the
  /// shadows is b.mask)
  public func picture(back b: Back) -> [UInt8] {
    render(b.w, b.h, clear: nil) { cb, enc in
      guard let m = b.mask as? CGCanvas, let blit = cb.makeBlitCommandEncoder() else { return false }
      let slot = Slot()
      _ = copy(m, &slot.mask, &maskTex, blit)
      blit.endEncoding()
      guard let e = enc() else { return false }
      encodeBack(e, b, b.w, b.h)
      e.endEncoding()
      return true
    }
  }
  /// the curtain alone, over an even grey (0…1): RGBA bytes, rows from the top, c.w × c.h
  public func picture(curtain c: Curtain, over grey: Double) -> [UInt8] {
    render(c.w, c.h, clear: grey) { _, enc in
      guard let e = enc() else { return false }
      encodeCurtain(e, c, Slot(), c.w, c.h)
      e.endEncoding()
      return true
    }
  }
  /// draws into a W × H texture and reads it back as RGBA bytes
  private func render(_ W: Int, _ H: Int, clear: Double?, _ body: (MTLCommandBuffer, () -> MTLRenderCommandEncoder?) -> Bool) -> [UInt8] {
    var tex: MTLTexture? = nil
    guard let t = target(&tex, W, H), let cb = queue.makeCommandBuffer(),
          let out = device.makeBuffer(length: W * H * 4, options: .storageModeShared) else { return [] }
    let rp = MTLRenderPassDescriptor()
    rp.colorAttachments[0].texture = t
    rp.colorAttachments[0].loadAction = .clear
    let g = clear ?? 0
    rp.colorAttachments[0].clearColor = MTLClearColor(red: g, green: g, blue: g, alpha: 1)
    rp.colorAttachments[0].storeAction = .store
    guard body(cb, { cb.makeRenderCommandEncoder(descriptor: rp) }), let blit = cb.makeBlitCommandEncoder() else { return [] }
    blit.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: W, height: H, depth: 1),
              to: out, destinationOffset: 0, destinationBytesPerRow: W * 4, destinationBytesPerImage: W * H * 4)
    blit.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    if let e = cb.error { StageRenderer.complain("the GPU failed: \(e)"); return [] }
    let p = out.contents().bindMemory(to: UInt8.self, capacity: W * H * 4)
    var rgba = [UInt8](repeating: 0, count: W * H * 4)
    let bgra = format == .bgra8Unorm
    for i in 0..<(W * H) {
      rgba[i * 4] = p[i * 4 + (bgra ? 2 : 0)]
      rgba[i * 4 + 1] = p[i * 4 + 1]
      rgba[i * 4 + 2] = p[i * 4 + (bgra ? 0 : 2)]
      rgba[i * 4 + 3] = p[i * 4 + 3]
    }
    return rgba
  }
}
#endif
