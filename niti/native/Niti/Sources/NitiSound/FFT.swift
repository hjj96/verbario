// FFT.swift — a plain radix-2 complex FFT, in place on separate real and imaginary arrays, in double (for the
// oscillators' wave tables, made once) and in float (for the hall's convolution, every 512 frames). Its twiddles come
// from JSMath's sin and cos, so it gives the same bits on every device.

import NitiCore

/// the bit-reversal permutation of 0..<n
private func bitReversal(_ n: Int) -> [Int] {
  var bits = 0
  while (1 << bits) < n { bits += 1 }
  return (0..<n).map { i in
    var r = 0, v = i
    for _ in 0..<bits {
      r = (r << 1) | (v & 1)
      v >>= 1
    }
    return r
  }
}

/// a complex FFT of n points in double; forward: X[k] = Σ x[j]·e^(-2πi·jk/n); inverse: without the 1/n
final class FFTd {
  let n: Int
  private let rev: [Int]
  private let cosT: [Double], sinT: [Double]

  init(_ n: Int) {
    self.n = n
    rev = bitReversal(n)
    cosT = (0..<(n / 2)).map { M.cos(2 * M.PI * Double($0) / Double(n)) }
    sinT = (0..<(n / 2)).map { M.sin(2 * M.PI * Double($0) / Double(n)) }
  }

  func transform(_ re: inout [Double], _ im: inout [Double], inverse: Bool) {
    for i in 0..<n {
      let j = rev[i]
      if j > i {
        re.swapAt(i, j)
        im.swapAt(i, j)
      }
    }
    let sign: Double = inverse ? 1 : -1
    var size = 2
    while size <= n {
      let half = size / 2, step = n / size
      var start = 0
      while start < n {
        for k in 0..<half {
          let wr = cosT[k * step], wi = sign * sinT[k * step]
          let a = start + k, b = a + half
          let tr = re[b] * wr - im[b] * wi
          let ti = re[b] * wi + im[b] * wr
          re[b] = re[a] - tr
          im[b] = im[a] - ti
          re[a] += tr
          im[a] += ti
        }
        start += size
      }
      size *= 2
    }
  }
}

/// the same in float, on buffers it owns (re, im), for the convolution's blocks
final class FFTf {
  let n: Int
  private let rev: [Int32]
  private let cosT: [Float], sinT: [Float]
  var re: [Float], im: [Float]

  init(_ n: Int) {
    self.n = n
    rev = bitReversal(n).map { Int32($0) }
    cosT = (0..<(n / 2)).map { Float(M.cos(2 * M.PI * Double($0) / Double(n))) }
    sinT = (0..<(n / 2)).map { Float(M.sin(2 * M.PI * Double($0) / Double(n))) }
    re = [Float](repeating: 0, count: n)
    im = [Float](repeating: 0, count: n)
  }

  func transform(inverse: Bool) {
    let n = self.n
    re.withUnsafeMutableBufferPointer { r in
      im.withUnsafeMutableBufferPointer { m in
        rev.withUnsafeBufferPointer { rv in
          cosT.withUnsafeBufferPointer { ct in
            sinT.withUnsafeBufferPointer { st in
              for i in 0..<n {
                let j = Int(rv[i])
                if j > i {
                  let t = r[i]; r[i] = r[j]; r[j] = t
                  let u = m[i]; m[i] = m[j]; m[j] = u
                }
              }
              let sign: Float = inverse ? 1 : -1
              var size = 2
              while size <= n {
                let half = size / 2, step = n / size
                var start = 0
                while start < n {
                  for k in 0..<half {
                    let wr = ct[k * step], wi = sign * st[k * step]
                    let a = start + k, b = a + half
                    let tr = r[b] * wr - m[b] * wi
                    let ti = r[b] * wi + m[b] * wr
                    r[b] = r[a] - tr
                    m[b] = m[a] - ti
                    r[a] += tr
                    m[a] += ti
                  }
                  start += size
                }
                size *= 2
              }
            }
          }
        }
      }
    }
  }
}
