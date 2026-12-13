// JSMath.swift — the numbers of the web build's JavaScript engine, to the last bit.
//
// The puzzles were made and checked in a browser (V8). A solution that holds there must hold on
// the phone, and a rope is chaotic: one different last bit in a sine becomes a different ending a
// few seconds later. Platform libm and V8 disagree in that last bit for sin, cos, atan2 and exp,
// so the functions below are V8's own: fdlibm as adapted in v8/src/base/ieee754.cc
// (tag 12.4.254.21), and the Math.hypot of V8's builtins. Plain IEEE arithmetic, so the same
// bits on every device.
//
// The following is adapted from fdlibm (http://www.netlib.org/fdlibm).
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunSoft, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// The original source code covered by the above license above has been
// modified significantly by Google Inc.
// Copyright 2016 the V8 project authors. All rights reserved.
// (BSD licence, see native/licenses/V8.txt)

import Foundation  // only for arguments beyond 2^19·π/2, which the game never makes

@inline(__always) private func hiWord(_ x: Double) -> Int32 { Int32(truncatingIfNeeded: x.bitPattern >> 32) }
@inline(__always) private func loWord(_ x: Double) -> UInt32 { UInt32(truncatingIfNeeded: x.bitPattern) }
@inline(__always) private func fromWords(_ hi: Int32, _ lo: UInt32) -> Double {
  Double(bitPattern: (UInt64(UInt32(bitPattern: hi)) << 32) | UInt64(lo))
}

public enum JSMath {
  public static let PI = 3.141592653589793

  // MARK: sin, cos

  private static func kernelCos(_ x: Double, _ y: Double) -> Double {
    let one = 1.0,
      C1 = 4.16666666666666019037e-02, C2 = -1.38888888888741095749e-03,
      C3 = 2.48015872894767294178e-05, C4 = -2.75573143513906633035e-07,
      C5 = 2.08757232129817482790e-09, C6 = -1.13596475577881948265e-11
    let ix = hiWord(x) & 0x7FFF_FFFF
    if ix < 0x3E40_0000 { return one }  // |x| < 2^-27: int(x) == 0
    let z = x * x
    let r = z * (C1 + z * (C2 + z * (C3 + z * (C4 + z * (C5 + z * C6)))))
    if ix < 0x3FD3_3333 { return one - (0.5 * z - (z * r - x * y)) }
    let qx = ix > 0x3FE9_0000 ? 0.28125 : fromWords(ix - 0x0020_0000, 0)
    let iz = 0.5 * z - qx, a = one - qx
    return a - (iz - (z * r - x * y))
  }

  private static func kernelSin(_ x: Double, _ y: Double, _ iy: Int) -> Double {
    let half = 0.5,
      S1 = -1.66666666666666324348e-01, S2 = 8.33333333332248946124e-03,
      S3 = -1.98412698298579493134e-04, S4 = 2.75573137070700676789e-06,
      S5 = -2.50507602534068634195e-08, S6 = 1.58969099521155010221e-10
    let ix = hiWord(x) & 0x7FFF_FFFF
    if ix < 0x3E40_0000 { return x }  // |x| < 2^-27
    let z = x * x, v = z * x
    let r = S2 + z * (S3 + z * (S4 + z * (S5 + z * S6)))
    if iy == 0 { return x + v * (S1 + z * r) }
    return x - ((z * (half * y - v * r) - y) - v * S1)
  }

  private static let npio2_hw: [Int32] = [
    0x3FF921FB, 0x400921FB, 0x4012D97C, 0x401921FB, 0x401F6A7A, 0x4022D97C,
    0x4025FDBB, 0x402921FB, 0x402C463A, 0x402F6A7A, 0x4031475C, 0x4032D97C,
    0x40346B9C, 0x4035FDBB, 0x40378FDB, 0x403921FB, 0x403AB41B, 0x403C463A,
    0x403DD85A, 0x403F6A7A, 0x40407E4C, 0x4041475C, 0x4042106C, 0x4042D97C,
    0x4043A28C, 0x40446B9C, 0x404534AC, 0x4045FDBB, 0x4046C6CB, 0x40478FDB,
    0x404858EB, 0x404921FB,
  ]

  /// x reduced by n·π/2 into (y0, y1); nil past the medium range (|x| > 2^19·π/2).
  private static func remPio2(_ x: Double) -> (n: Int32, y0: Double, y1: Double)? {
    let half = 0.5,
      invpio2 = 6.36619772367581382433e-01,
      pio2_1 = 1.57079632673412561417e+00, pio2_1t = 6.07710050650619224932e-11,
      pio2_2 = 6.07710050630396597660e-11, pio2_2t = 2.02226624879595063154e-21,
      pio2_3 = 2.02226624871116645580e-21, pio2_3t = 8.47842766036889956997e-32
    let hx = hiWord(x), ix = hx & 0x7FFF_FFFF
    if ix <= 0x3FE9_21FB { return (0, x, 0) }
    if ix < 0x4002_D97C {  // |x| < 3π/4, n = ±1
      if hx > 0 {
        var z = x - pio2_1
        if ix != 0x3FF9_21FB {
          let y0 = z - pio2_1t
          return (1, y0, (z - y0) - pio2_1t)
        }
        z -= pio2_2
        let y0 = z - pio2_2t
        return (1, y0, (z - y0) - pio2_2t)
      } else {
        var z = x + pio2_1
        if ix != 0x3FF9_21FB {
          let y0 = z + pio2_1t
          return (-1, y0, (z - y0) + pio2_1t)
        }
        z += pio2_2
        let y0 = z + pio2_2t
        return (-1, y0, (z - y0) + pio2_2t)
      }
    }
    if ix <= 0x4139_21FB {  // |x| <= 2^19·π/2
      var t = abs(x)
      let n = Int32(t * invpio2 + half)
      let fn = Double(n)
      var r = t - fn * pio2_1
      var w = fn * pio2_1t
      var y0: Double
      if n < 32 && ix != npio2_hw[Int(n) - 1] {
        y0 = r - w
      } else {
        let j = ix >> 20
        y0 = r - w
        var high = hiWord(y0)
        var i = j - ((high >> 20) & 0x7FF)
        if i > 16 {
          t = r
          w = fn * pio2_2
          r = t - w
          w = fn * pio2_2t - ((t - r) - w)
          y0 = r - w
          high = hiWord(y0)
          i = j - ((high >> 20) & 0x7FF)
          if i > 49 {
            t = r
            w = fn * pio2_3
            r = t - w
            w = fn * pio2_3t - ((t - r) - w)
            y0 = r - w
          }
        }
      }
      let y1 = (r - y0) - w
      return hx < 0 ? (-n, -y0, -y1) : (n, y0, y1)
    }
    return nil
  }

  public static func sin(_ x: Double) -> Double {
    let ix = hiWord(x) & 0x7FFF_FFFF
    if ix <= 0x3FE9_21FB { return kernelSin(x, 0, 0) }
    if ix >= 0x7FF0_0000 { return x - x }
    guard let (n, y0, y1) = remPio2(x) else { return Foundation.sin(x) }
    switch n & 3 {
    case 0: return kernelSin(y0, y1, 1)
    case 1: return kernelCos(y0, y1)
    case 2: return -kernelSin(y0, y1, 1)
    default: return -kernelCos(y0, y1)
    }
  }

  public static func cos(_ x: Double) -> Double {
    let ix = hiWord(x) & 0x7FFF_FFFF
    if ix <= 0x3FE9_21FB { return kernelCos(x, 0) }
    if ix >= 0x7FF0_0000 { return x - x }
    guard let (n, y0, y1) = remPio2(x) else { return Foundation.cos(x) }
    switch n & 3 {
    case 0: return kernelCos(y0, y1)
    case 1: return -kernelSin(y0, y1, 1)
    case 2: return -kernelCos(y0, y1)
    default: return kernelSin(y0, y1, 1)
    }
  }

  // MARK: atan, atan2

  private static let atanhi: [Double] = [
    4.63647609000806093515e-01, 7.85398163397448278999e-01,
    9.82793723247329054082e-01, 1.57079632679489655800e+00,
  ]
  private static let atanlo: [Double] = [
    2.26987774529616870924e-17, 3.06161699786838301793e-17,
    1.39033110312309984516e-17, 6.12323399573676603587e-17,
  ]
  private static let aT: [Double] = [
    3.33333333333329318027e-01, -1.99999999998764832476e-01,
    1.42857142725034663711e-01, -1.11111104054623557880e-01,
    9.09088713343650656196e-02, -7.69187620504482999495e-02,
    6.66107313738753120669e-02, -5.83357013379057348645e-02,
    4.97687799461593236017e-02, -3.65315727442169155270e-02,
    1.62858201153657823623e-02,
  ]

  public static func atan(_ x0: Double) -> Double {
    let one = 1.0
    var x = x0
    let hx = hiWord(x), ix = hx & 0x7FFF_FFFF
    var id: Int
    if ix >= 0x4410_0000 {  // |x| >= 2^66
      let low = loWord(x)
      if ix > 0x7FF0_0000 || (ix == 0x7FF0_0000 && low != 0) { return x + x }
      return hx > 0 ? atanhi[3] + atanlo[3] : -atanhi[3] - atanlo[3]
    }
    if ix < 0x3FDC_0000 {  // |x| < 0.4375
      if ix < 0x3E40_0000 { return x }  // |x| < 2^-27
      id = -1
    } else {
      x = abs(x)
      if ix < 0x3FF3_0000 {  // |x| < 1.1875
        if ix < 0x3FE6_0000 {
          id = 0
          x = (2.0 * x - one) / (2.0 + x)
        } else {
          id = 1
          x = (x - one) / (x + one)
        }
      } else {
        if ix < 0x4003_8000 {  // |x| < 2.4375
          id = 2
          x = (x - 1.5) / (one + 1.5 * x)
        } else {
          id = 3
          x = -1.0 / x
        }
      }
    }
    var z = x * x
    let w = z * z
    let s1 = z * (aT[0] + w * (aT[2] + w * (aT[4] + w * (aT[6] + w * (aT[8] + w * aT[10])))))
    let s2 = w * (aT[1] + w * (aT[3] + w * (aT[5] + w * (aT[7] + w * aT[9]))))
    if id < 0 { return x - x * (s1 + s2) }
    z = atanhi[id] - ((x * (s1 + s2) - atanlo[id]) - x)
    return hx < 0 ? -z : z
  }

  public static func atan2(_ y: Double, _ x: Double) -> Double {
    let tiny = 1.0e-300, zero = 0.0,
      pi_o_4 = 7.8539816339744827900E-01, pi_o_2 = 1.5707963267948965580E+00,
      pi = 3.1415926535897931160E+00, pi_lo = 1.2246467991473531772E-16
    if x.isNaN || y.isNaN { return x + y }
    let hx = hiWord(x), lx = loWord(x), ix = hx & 0x7FFF_FFFF
    let hy = hiWord(y), ly = loWord(y), iy = hy & 0x7FFF_FFFF
    if hx &- 0x3FF0_0000 == 0 && lx == 0 { return atan(y) }  // x = 1.0
    var m = ((hy >> 31) & 1) | ((hx >> 30) & 2)  // 2·sign(x) + sign(y)
    if iy == 0 && ly == 0 {  // y = ±0
      switch m {
      case 0, 1: return y
      case 2: return pi + tiny
      default: return -pi - tiny
      }
    }
    if ix == 0 && lx == 0 { return hy < 0 ? -pi_o_2 - tiny : pi_o_2 + tiny }  // x = ±0
    if ix == 0x7FF0_0000 {  // x = ±inf
      if iy == 0x7FF0_0000 {
        switch m {
        case 0: return pi_o_4 + tiny
        case 1: return -pi_o_4 - tiny
        case 2: return 3.0 * pi_o_4 + tiny
        default: return -3.0 * pi_o_4 - tiny
        }
      } else {
        switch m {
        case 0: return zero
        case 1: return -zero
        case 2: return pi + tiny
        default: return -pi - tiny
        }
      }
    }
    if iy == 0x7FF0_0000 { return hy < 0 ? -pi_o_2 - tiny : pi_o_2 + tiny }
    let k = (iy - ix) >> 20
    var z: Double
    if k > 60 {
      z = pi_o_2 + 0.5 * pi_lo
      m &= 1
    } else if hx < 0 && k < -60 {
      z = 0.0
    } else {
      z = atan(abs(y / x))
    }
    switch m {
    case 0: return z
    case 1: return -z
    case 2: return pi - (z - pi_lo)
    default: return (z - pi_lo) - pi
    }
  }

  // MARK: exp

  public static func exp(_ x0: Double) -> Double {
    let one = 1.0,
      halF: [Double] = [0.5, -0.5],
      o_threshold = 7.09782712893383973096e+02, u_threshold = -7.45133219101941108420e+02,
      ln2HI: [Double] = [6.93147180369123816490e-01, -6.93147180369123816490e-01],
      ln2LO: [Double] = [1.90821492927058770002e-10, -1.90821492927058770002e-10],
      invln2 = 1.44269504088896338700e+00,
      P1 = 1.66666666666666019037e-01, P2 = -2.77777777770155933842e-03,
      P3 = 6.61375632143793436117e-05, P4 = -1.65339022054652515390e-06,
      P5 = 4.13813679705723846039e-08,
      E = 2.718281828459045,
      huge = 1.0e+300, twom1000 = 9.33263618503218878990e-302, two1023 = 8.988465674311579539e307
    var x = x0
    var hi = 0.0, lo = 0.0
    var k: Int32 = 0
    var hx = UInt32(bitPattern: hiWord(x))
    let xsb = Int((hx >> 31) & 1)
    hx &= 0x7FFF_FFFF
    if hx >= 0x4086_2E42 {  // |x| >= 709.78...
      if hx >= 0x7FF0_0000 {
        if ((hx & 0xFFFFF) | loWord(x)) != 0 { return x + x }
        return xsb == 0 ? x : 0.0
      }
      if x > o_threshold { return huge * huge }
      if x < u_threshold { return twom1000 * twom1000 }
    }
    if hx > 0x3FD6_2E42 {  // |x| > 0.5 ln2
      if hx < 0x3FF0_A2B2 {  // and |x| < 1.5 ln2
        if x == 1.0 { return E }
        hi = x - ln2HI[xsb]
        lo = ln2LO[xsb]
        k = Int32(1 - xsb - xsb)
      } else {
        k = Int32(invln2 * x + halF[xsb])
        let t = Double(k)
        hi = x - t * ln2HI[0]
        lo = t * ln2LO[0]
      }
      x = hi - lo
    } else if hx < 0x3E30_0000 {  // |x| < 2^-28
      return one + x
    } else {
      k = 0
    }
    let t = x * x
    let twopk: Double
    if k >= -1021 {
      twopk = fromWords(0x3FF0_0000 &+ Int32(bitPattern: UInt32(bitPattern: k) << 20), 0)
    } else {
      twopk = fromWords(0x3FF0_0000 &+ Int32(bitPattern: UInt32(bitPattern: k + 1000) << 20), 0)
    }
    let c = x - t * (P1 + t * (P2 + t * (P3 + t * (P4 + t * P5))))
    if k == 0 { return one - ((x * c) / (c - 2.0) - x) }
    let y = one - ((lo - (x * c) / (2.0 - c)) - hi)
    if k >= -1021 {
      if k == 1024 { return y * 2.0 * two1023 }
      return y * twopk
    }
    return y * twopk * twom1000
  }

  // MARK: hypot, pow and the rest of Math

  /// V8's Math.hypot: normalise by the largest, Kahan-sum the squares.
  public static func hypot(_ a: Double, _ b: Double) -> Double {
    if a.isInfinite || b.isInfinite { return .infinity }
    if a.isNaN || b.isNaN { return .nan }
    let x = abs(a), y = abs(b)
    let mx = x > y ? x : y
    if mx == 0 { return 0 }
    var sum = 0.0, comp = 0.0
    var n = x / mx, summand = n * n - comp, pre = sum + summand
    comp = (pre - sum) - summand
    sum = pre
    n = y / mx
    summand = n * n - comp
    pre = sum + summand
    sum = pre
    return sum.squareRoot() * mx
  }

  /// Math.pow(x, 2): fdlibm answers x*x for y = 2.
  @inline(__always) public static func sq(_ x: Double) -> Double { x * x }

  /// Math.round as V8 does it: ceil, then step back if that went more than half up.
  /// Ties go up, and -0.5 <= x < 0 gives -0.
  public static func round(_ x: Double) -> Double {
    let c = x.rounded(.up)
    return c - 0.5 <= x ? c : c - 1
  }

  /// Math.sign, keeping ±0 and NaN.
  @inline(__always) public static func sign(_ x: Double) -> Double {
    if x > 0 { return 1 }
    if x < 0 { return -1 }
    return x
  }

  /// Math.min of two: NaN wins, -0 is below +0.
  @inline(__always) public static func min(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a < b { return a }
    if b < a { return b }
    return a.sign == .minus ? a : b
  }

  /// Math.max of two: NaN wins, +0 is above -0.
  @inline(__always) public static func max(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a > b { return a }
    if b > a { return b }
    return a.sign == .minus ? b : a
  }

  @inline(__always) public static func min(_ a: Double, _ b: Double, _ c: Double) -> Double { min(min(a, b), c) }
  @inline(__always) public static func max(_ a: Double, _ b: Double, _ c: Double) -> Double { max(max(a, b), c) }
  @inline(__always) public static func floor(_ x: Double) -> Double { x.rounded(.down) }
  @inline(__always) public static func ceil(_ x: Double) -> Double { x.rounded(.up) }
  @inline(__always) public static func abs(_ x: Double) -> Double { Swift.abs(x) }
  @inline(__always) public static func sqrt(_ x: Double) -> Double { x.squareRoot() }
}
