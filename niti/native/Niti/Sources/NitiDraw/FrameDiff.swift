// FrameDiff.swift — how far two frames are apart, each laid on black first (what the stage shows): the share of pixels
// that differ, and the same after a 3×3 blur, where a difference only along an antialiased edge fades out.

public struct FrameDiff {
  public let width: Int, height: Int
  /// mean of the largest channel difference (0...255)
  public let mean: Double
  /// shares of pixels (0...1) whose largest channel difference is over 32, over 64, and over 24 after the blur
  public let over32: Double, over64: Double, blurredOver24: Double
  /// A | B | difference (red where it survives the blur), straight RGBA, 3·width × height
  public let picture: [UInt8]
  /// where the blurred differences are: 50-pixel tiles (left, top) with how many, the worst first (at most 8)
  public let tiles: [(x: Int, y: Int, n: Int)]

  public init(_ a: [UInt8], _ b: [UInt8], width w: Int, height h: Int, picture want: Bool = true) {
    width = w; height = h
    func onBlack(_ p: [UInt8]) -> [Int] {
      var o = [Int](repeating: 0, count: w * h * 3)
      for i in 0..<(w * h) {
        let al = Int(p[i * 4 + 3])
        for c in 0..<3 { o[i * 3 + c] = (Int(p[i * 4 + c]) * al + 127) / 255 }
      }
      return o
    }
    func blur(_ q: [Int]) -> [Int] {
      var o = q
      for y in 0..<h {
        for x in 0..<w {
          for c in 0..<3 {
            var s = 0, k = 0
            for dy in -1...1 {
              let Y = y + dy
              if Y < 0 || Y >= h { continue }
              for dx in -1...1 {
                let X = x + dx
                if X < 0 || X >= w { continue }
                s += q[(Y * w + X) * 3 + c]; k += 1
              }
            }
            o[(y * w + x) * 3 + c] = s / k
          }
        }
      }
      return o
    }
    let qa = onBlack(a), qb = onBlack(b), ba = blur(qa), bb = blur(qb)
    var o32 = 0, o64 = 0, ob = 0, sum = 0
    let tw = (w + 49) / 50
    var tile = [Int](repeating: 0, count: tw * ((h + 49) / 50))
    var img = want ? [UInt8](repeating: 255, count: w * 3 * h * 4) : []
    for i in 0..<(w * h) {
      var d = 0, db = 0
      for c in 0..<3 {
        d = max(d, abs(qa[i * 3 + c] - qb[i * 3 + c]))
        db = max(db, abs(ba[i * 3 + c] - bb[i * 3 + c]))
      }
      sum += d
      if d > 32 { o32 += 1 }
      if d > 64 { o64 += 1 }
      if db > 24 { ob += 1; tile[(i / w / 50) * tw + (i % w) / 50] += 1 }
      if want {
        let y = i / w, x = i % w
        for (k, q) in [qa, qb].enumerated() {
          let j = (y * w * 3 + k * w + x) * 4
          img[j] = UInt8(q[i * 3]); img[j + 1] = UInt8(q[i * 3 + 1]); img[j + 2] = UInt8(q[i * 3 + 2]); img[j + 3] = 255
        }
        let j = (y * w * 3 + 2 * w + x) * 4, v = UInt8(min(255, d * 3))
        img[j] = db > 24 ? 255 : v; img[j + 1] = db > 24 ? 0 : v; img[j + 2] = db > 24 ? 0 : v; img[j + 3] = 255
      }
    }
    let n = Double(max(1, w * h))
    mean = Double(sum) / n; over32 = Double(o32) / n; over64 = Double(o64) / n; blurredOver24 = Double(ob) / n
    picture = img
    tiles = Array(tile.enumerated().filter { $0.element > 0 }.sorted { $0.element > $1.element }.prefix(8)
      .map { (x: ($0.offset % tw) * 50, y: ($0.offset / tw) * 50, n: $0.element) })
  }

  public var summary: String {
    func pct(_ v: Double) -> String { String(Double(Int(v * 100_000 + 0.5)) / 1000) + "%" }
    let worst = tiles.map { "(\($0.x),\($0.y)):\($0.n)" }.joined(separator: " ")
    return "\(width)x\(height)  mean \(Double(Int(mean * 100 + 0.5)) / 100)  >32: \(pct(over32))  >64: \(pct(over64))  blurred >24: \(pct(blurredOver24))" + (worst.isEmpty ? "" : "  tiles " + worst)
  }
}
