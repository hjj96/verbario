// Libm.swift — the few functions of fdlibm that Chromium's Web Audio calls beyond those of JSMath (pow, log, log2,
// log10, asin), as in Chromium's third_party/fdlibm/ieee754.cc, so that a sound is computed to the same bits on every
// device; and the float functions its audio code takes from fdlibm or from the C library (powf, log10f, log2f, expf,
// exp2f, asinf), all made here from these double functions and rounded once to float.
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

import NitiCore

/// the JS engine's math (fdlibm), which is also what Chromium's audio code calls
typealias M = JSMath

@inline(__always) private func hi(_ x: Double) -> Int32 { Int32(truncatingIfNeeded: x.bitPattern >> 32) }
@inline(__always) private func lo(_ x: Double) -> UInt32 { UInt32(truncatingIfNeeded: x.bitPattern) }
@inline(__always) private func words(_ h: Int32, _ l: UInt32) -> Double {
  Double(bitPattern: (UInt64(UInt32(bitPattern: h)) << 32) | UInt64(l))
}
@inline(__always) private func withHi(_ x: Double, _ h: Int32) -> Double { words(h, lo(x)) }
@inline(__always) private func withLo(_ x: Double, _ l: UInt32) -> Double { words(hi(x), l) }

enum F {
  // MARK: log

  static func log(_ x0: Double) -> Double {
    let ln2_hi = 6.93147180369123816490e-01, ln2_lo = 1.90821492927058770002e-10, two54 = 1.80143985094819840000e+16,
      Lg1 = 6.666666666666735130e-01, Lg2 = 3.999999999940941908e-01, Lg3 = 2.857142874366239149e-01,
      Lg4 = 2.222219843214978396e-01, Lg5 = 1.818357216161805012e-01, Lg6 = 1.531383769920937332e-01,
      Lg7 = 1.479819860511658591e-01
    var x = x0
    var hx = hi(x)
    let lx = lo(x)
    var k: Int32 = 0
    if hx < 0x0010_0000 {
      if ((hx & 0x7FFF_FFFF) | Int32(bitPattern: lx)) == 0 { return -.infinity }
      if hx < 0 { return .nan }
      k -= 54
      x *= two54
      hx = hi(x)
    }
    if hx >= 0x7FF0_0000 { return x + x }
    k += (hx >> 20) - 1023
    hx &= 0x000F_FFFF
    var i = (hx &+ 0x95F64) & 0x10_0000
    x = withHi(x, hx | (i ^ 0x3FF0_0000))
    k += i >> 20
    let f = x - 1.0
    if (0x000F_FFFF & (2 &+ hx)) < 3 {
      if f == 0 {
        if k == 0 { return 0 }
        let dk = Double(k)
        return dk * ln2_hi + dk * ln2_lo
      }
      let R = f * f * (0.5 - 0.33333333333333333 * f)
      if k == 0 { return f - R }
      let dk = Double(k)
      return dk * ln2_hi - ((R - dk * ln2_lo) - f)
    }
    let s = f / (2.0 + f)
    let dk = Double(k)
    let z = s * s
    i = hx &- 0x6147A
    let w = z * z
    let j = 0x6B851 &- hx
    let t1 = w * (Lg2 + w * (Lg4 + w * Lg6))
    let t2 = z * (Lg1 + w * (Lg3 + w * (Lg5 + w * Lg7)))
    i |= j
    let R = t2 + t1
    if i > 0 {
      let hfsq = 0.5 * f * f
      if k == 0 { return f - (hfsq - s * (hfsq + R)) }
      return dk * ln2_hi - ((hfsq - (s * (hfsq + R) + dk * ln2_lo)) - f)
    }
    if k == 0 { return f - s * (f - R) }
    return dk * ln2_hi - ((s * (f - R) - dk * ln2_lo) - f)
  }

  @inline(__always) private static func kLog1p(_ f: Double) -> Double {
    let Lg1 = 6.666666666666735130e-01, Lg2 = 3.999999999940941908e-01, Lg3 = 2.857142874366239149e-01,
      Lg4 = 2.222219843214978396e-01, Lg5 = 1.818357216161805012e-01, Lg6 = 1.531383769920937332e-01,
      Lg7 = 1.479819860511658591e-01
    let s = f / (2.0 + f)
    let z = s * s
    let w = z * z
    let t1 = w * (Lg2 + w * (Lg4 + w * Lg6))
    let t2 = z * (Lg1 + w * (Lg3 + w * (Lg5 + w * Lg7)))
    let R = t2 + t1
    let hfsq = 0.5 * f * f
    return s * (hfsq + R)
  }

  static func log2(_ x0: Double) -> Double {
    let two54 = 1.80143985094819840000e+16, ivln2hi = 1.44269504072144627571e+00, ivln2lo = 1.67517131648865118353e-10
    var x = x0
    var hx = hi(x)
    let lx = lo(x)
    var k: Int32 = 0
    if hx < 0x0010_0000 {
      if ((hx & 0x7FFF_FFFF) | Int32(bitPattern: lx)) == 0 { return -.infinity }
      if hx < 0 { return .nan }
      k -= 54
      x *= two54
      hx = hi(x)
    }
    if hx >= 0x7FF0_0000 { return x + x }
    if hx == 0x3FF0_0000 && lx == 0 { return 0 }
    k += (hx >> 20) - 1023
    hx &= 0x000F_FFFF
    let i = (hx &+ 0x95F64) & 0x10_0000
    x = withHi(x, hx | (i ^ 0x3FF0_0000))
    k += i >> 20
    let y = Double(k)
    let f = x - 1.0
    let hfsq = 0.5 * f * f
    let r = kLog1p(f)
    var h = f - hfsq
    h = withLo(h, 0)
    let l = (f - h) - hfsq + r
    var valHi = h * ivln2hi
    var valLo = (l + h) * ivln2lo + l * ivln2hi
    let w = y + valHi
    valLo += (y - w) + valHi
    valHi = w
    return valLo + valHi
  }

  static func log10(_ x0: Double) -> Double {
    let two54 = 1.80143985094819840000e+16, ivln10 = 4.34294481903251816668e-01,
      log10_2hi = 3.01029995663611771306e-01, log10_2lo = 3.69423907715893078616e-13
    var x = x0
    var hx = hi(x)
    var lx = lo(x)
    var k: Int32 = 0
    if hx < 0x0010_0000 {
      if ((hx & 0x7FFF_FFFF) | Int32(bitPattern: lx)) == 0 { return -.infinity }
      if hx < 0 { return .nan }
      k -= 54
      x *= two54
      hx = hi(x)
      lx = lo(x)
    }
    if hx >= 0x7FF0_0000 { return x + x }
    if hx == 0x3FF0_0000 && lx == 0 { return 0 }
    k += (hx >> 20) - 1023
    let i = Int32(bitPattern: (UInt32(bitPattern: k) & 0x8000_0000) >> 31)
    hx = (hx & 0x000F_FFFF) | ((0x3FF - i) << 20)
    let y = Double(k + i)
    x = words(hx, lx)
    let z = y * log10_2lo + ivln10 * log(x)
    return z + y * log10_2hi
  }

  // MARK: pow

  static func pow(_ x: Double, _ y: Double) -> Double {
    let bp: [Double] = [1.0, 1.5], dp_h: [Double] = [0.0, 5.84962487220764160156e-01],
      dp_l: [Double] = [0.0, 1.35003920212974897128e-08],
      zero = 0.0, one = 1.0, two = 2.0, two53 = 9007199254740992.0, huge = 1.0e300, tiny = 1.0e-300,
      L1 = 5.99999999999994648725e-01, L2 = 4.28571428578550184252e-01, L3 = 3.33333329818377432918e-01,
      L4 = 2.72728123808534006489e-01, L5 = 2.30660745775561754067e-01, L6 = 2.06975017800338417784e-01,
      P1 = 1.66666666666666019037e-01, P2 = -2.77777777770155933842e-03, P3 = 6.61375632143793436117e-05,
      P4 = -1.65339022054652515390e-06, P5 = 4.13813679705723846039e-08,
      lg2 = 6.93147180559945286227e-01, lg2_h = 6.93147182464599609375e-01, lg2_l = -1.90465429995776804525e-09,
      ovt = 8.0085662595372944372e-0017,
      cp = 9.61796693925975554329e-01, cp_h = 9.61796700954437255859e-01, cp_l = -7.02846165095275826516e-09,
      ivln2 = 1.44269504088896338700e+00, ivln2_h = 1.44269502162933349609e+00, ivln2_l = 1.92596299112661746887e-08

    let hx = hi(x), lx = lo(x), hy = hi(y), ly = lo(y)
    var ix = hx & 0x7FFF_FFFF
    let iy = hy & 0x7FFF_FFFF
    if (iy | Int32(bitPattern: ly)) == 0 { return one }
    if ix > 0x7FF0_0000 || (ix == 0x7FF0_0000 && lx != 0) || iy > 0x7FF0_0000 || (iy == 0x7FF0_0000 && ly != 0) {
      return x + y
    }
    var yisint: Int32 = 0
    if hx < 0 {
      if iy >= 0x4340_0000 {
        yisint = 2
      } else if iy >= 0x3FF0_0000 {
        let k = (iy >> 20) - 0x3FF
        if k > 20 {
          let j = ly >> UInt32(52 - k)
          if (j << UInt32(52 - k)) == ly { yisint = 2 - Int32(j & 1) }
        } else if ly == 0 {
          let j = iy >> (20 - k)
          if (j << (20 - k)) == iy { yisint = 2 - (j & 1) }
        }
      }
    }
    if ly == 0 {
      if iy == 0x7FF0_0000 {
        if ((ix &- 0x3FF0_0000) | Int32(bitPattern: lx)) == 0 { return y - y }
        if ix >= 0x3FF0_0000 { return hy >= 0 ? y : zero }
        return hy < 0 ? -y : zero
      }
      if iy == 0x3FF0_0000 { return hy < 0 ? one / x : x }
      if hy == 0x4000_0000 { return x * x }
      if hy == 0x3FE0_0000 && hx >= 0 { return x.squareRoot() }
    }
    var ax = Swift.abs(x)
    if lx == 0 && (ix == 0x7FF0_0000 || ix == 0 || ix == 0x3FF0_0000) {
      var z = ax
      if hy < 0 { z = one / z }
      if hx < 0 {
        if ((ix &- 0x3FF0_0000) | yisint) == 0 {
          z = .nan
        } else if yisint == 1 {
          z = -z
        }
      }
      return z
    }
    var n = (hx >> 31) + 1
    if (n | yisint) == 0 { return .nan }
    var s = one
    if (n | (yisint - 1)) == 0 { s = -one }

    var t1: Double, t2: Double
    if iy > 0x41E0_0000 {
      if iy > 0x43F0_0000 {
        if ix <= 0x3FEF_FFFF { return hy < 0 ? huge * huge : tiny * tiny }
        if ix >= 0x3FF0_0000 { return hy > 0 ? huge * huge : tiny * tiny }
      }
      if ix < 0x3FEF_FFFF { return hy < 0 ? s * huge * huge : s * tiny * tiny }
      if ix > 0x3FF0_0000 { return hy > 0 ? s * huge * huge : s * tiny * tiny }
      let t = ax - one
      let w = (t * t) * (0.5 - t * (0.3333333333333333333333 - t * 0.25))
      let u = ivln2_h * t
      let v = t * ivln2_l - w * ivln2
      t1 = withLo(u + v, 0)
      t2 = v - (t1 - u)
    } else {
      n = 0
      if ix < 0x0010_0000 {
        ax *= two53
        n -= 53
        ix = hi(ax)
      }
      n += (ix >> 20) - 0x3FF
      let j = ix & 0x000F_FFFF
      ix = j | 0x3FF0_0000
      var k = 0
      if j <= 0x3988E {
        k = 0
      } else if j < 0xBB67A {
        k = 1
      } else {
        k = 0
        n += 1
        ix -= 0x0010_0000
      }
      ax = withHi(ax, ix)
      let u = ax - bp[k]
      let v = one / (ax + bp[k])
      let ss = u * v
      let s_h = withLo(ss, 0)
      var t_h = words(((ix >> 1) | 0x2000_0000) &+ 0x0008_0000 &+ Int32(k << 18), 0)
      var t_l = ax - (t_h - bp[k])
      let s_l = v * ((u - s_h * t_h) - s_h * t_l)
      var s2 = ss * ss
      var r = s2 * s2 * (L1 + s2 * (L2 + s2 * (L3 + s2 * (L4 + s2 * (L5 + s2 * L6)))))
      r += s_l * (s_h + ss)
      s2 = s_h * s_h
      t_h = withLo(3.0 + s2 + r, 0)
      t_l = r - ((t_h - 3.0) - s2)
      let uu = s_h * t_h
      let vv = s_l * t_h + t_l * ss
      let p_h = withLo(uu + vv, 0)
      let p_l = vv - (p_h - uu)
      let z_h = cp_h * p_h
      let z_l = cp_l * p_h + p_l * cp + dp_l[k]
      let t = Double(n)
      t1 = withLo(((z_h + z_l) + dp_h[k]) + t, 0)
      t2 = z_l - (((t1 - t) - dp_h[k]) - z_h)
    }

    let y1 = withLo(y, 0)
    let p_l = (y - y1) * t1 + y * t2
    var p_h = y1 * t1
    var z = p_l + p_h
    var j = hi(z)
    let i0 = Int32(bitPattern: lo(z))
    if j >= 0x4090_0000 {
      if ((j &- 0x4090_0000) | i0) != 0 { return s * huge * huge }
      if p_l + ovt > z - p_h { return s * huge * huge }
    } else if (j & 0x7FFF_FFFF) >= 0x4090_CC00 {
      if ((j &- Int32(bitPattern: 0xC090_CC00)) | i0) != 0 { return s * tiny * tiny }
      if p_l <= z - p_h { return s * tiny * tiny }
    }
    let i = j & 0x7FFF_FFFF
    var k = (i >> 20) - 0x3FF
    n = 0
    if i > 0x3FE0_0000 {
      n = j &+ (0x0010_0000 >> (k + 1))
      k = ((n & 0x7FFF_FFFF) >> 20) - 0x3FF
      let t = words(n & ~(0x000F_FFFF >> k), 0)
      n = ((n & 0x000F_FFFF) | 0x0010_0000) >> (20 - k)
      if j < 0 { n = -n }
      p_h -= t
    }
    let t = withLo(p_l + p_h, 0)
    let u = t * lg2_h
    let v = (p_l - (t - p_h)) * lg2 + t * lg2_l
    z = u + v
    let w = v - (z - u)
    let tt = z * z
    let tt1 = z - tt * (P1 + tt * (P2 + tt * (P3 + tt * (P4 + tt * P5))))
    let r = (z * tt1) / ((tt1 - two) - (w + z * w))
    z = one - (r - z)
    j = hi(z)
    j = j &+ Int32(bitPattern: UInt32(bitPattern: n) << 20)
    if (j >> 20) <= 0 {
      z = scalbn(z, Int(n))
    } else {
      z = withHi(z, hi(z) &+ Int32(bitPattern: UInt32(bitPattern: n) << 20))
    }
    return s * z
  }

  /// z·2^n, as the C library's scalbn (only reached for results below the smallest normal double)
  private static func scalbn(_ z: Double, _ n: Int) -> Double {
    var x = z, m = n
    while m < -1000 { x *= 0x1p-1000; m += 1000 }
    while m > 1000 { x *= 0x1p1000; m -= 1000 }
    return x * Double(sign: .plus, exponent: m, significand: 1)
  }

  // MARK: asin

  static func asin(_ x: Double) -> Double {
    let one = 1.0, huge = 1.000e+300,
      pio2_hi = 1.57079632679489655800e+00, pio2_lo = 6.12323399573676603587e-17, pio4_hi = 7.85398163397448278999e-01,
      pS0 = 1.66666666666666657415e-01, pS1 = -3.25565818622400915405e-01, pS2 = 2.01212532134862925881e-01,
      pS3 = -4.00555345006794114027e-02, pS4 = 7.91534994289814532176e-04, pS5 = 3.47933107596021167570e-05,
      qS1 = -2.40339491173441421878e+00, qS2 = 2.02094576023350569471e+00, qS3 = -6.88283971605453293030e-01,
      qS4 = 7.70381505559019352791e-02
    var t = 0.0
    let hx = hi(x)
    let ix = hx & 0x7FFF_FFFF
    if ix >= 0x3FF0_0000 {
      if ((ix &- 0x3FF0_0000) | Int32(bitPattern: lo(x))) == 0 { return x * pio2_hi + x * pio2_lo }
      return .nan
    } else if ix < 0x3FE0_0000 {
      if ix < 0x3E40_0000 {
        if huge + x > one { return x }
      } else {
        t = x * x
      }
      let p = t * (pS0 + t * (pS1 + t * (pS2 + t * (pS3 + t * (pS4 + t * pS5)))))
      let q = one + t * (qS1 + t * (qS2 + t * (qS3 + t * qS4)))
      let w = p / q
      return x + x * w
    }
    var w = one - Swift.abs(x)
    t = w * 0.5
    var p = t * (pS0 + t * (pS1 + t * (pS2 + t * (pS3 + t * (pS4 + t * pS5)))))
    var q = one + t * (qS1 + t * (qS2 + t * (qS3 + t * qS4)))
    let s = t.squareRoot()
    if ix >= 0x3FEF_3333 {
      w = p / q
      t = pio2_hi - (2.0 * (s + s * w) - pio2_lo)
    } else {
      w = withLo(s, 0)
      let c = (t - w * w) / (s + w)
      let r = p / q
      p = 2.0 * s * r - (pio2_lo - 2.0 * c)
      q = pio4_hi - 2.0 * w
      t = pio4_hi - (p - q)
    }
    return hx > 0 ? t : -t
  }
}

// MARK: the float functions of the audio code

@inline(__always) func powf_(_ x: Float, _ y: Float) -> Float { Float(F.pow(Double(x), Double(y))) }
@inline(__always) func log10f_(_ x: Float) -> Float { Float(F.log10(Double(x))) }
@inline(__always) func log2f_(_ x: Float) -> Float { Float(F.log2(Double(x))) }
@inline(__always) func expf_(_ x: Float) -> Float { Float(M.exp(Double(x))) }
@inline(__always) func exp2f_(_ x: Float) -> Float { Float(F.pow(2, Double(x))) }
@inline(__always) func asinf_(_ x: Float) -> Float { Float(F.asin(Double(x))) }
/// 10^(dB/20) and back (audio_utilities)
@inline(__always) func decibelsToLinear(_ db: Float) -> Float { powf_(10, 0.05 * db) }
@inline(__always) func linearToDecibels(_ x: Float) -> Float { 20 * log10f_(x) }
