// Wave.swift — the tables an oscillator reads its wave from, as Chromium makes them
// (third_party/blink/renderer/modules/webaudio/periodic_wave_handler.cc): for each third of an octave a table of one
// period with only the partials that stay below Nyquist there, so that a high note is not aliased; an oscillator
// blends the two tables around its pitch. The partials are summed here with a double FFT and kept in float: Chromium
// sums them with a float FFT (PFFFT), whose roundoff (a float step or two) is not copied, so a wave other than a sine
// differs from Chromium's by about a millionth of its level (-120 dB), the same all the way through.

import NitiCore

enum WaveType { case sine, square, sawtooth, triangle }

final class PeriodicWave {
  /// the length of a table (a power of two)
  let size: Int
  let ranges: Int
  let lowest: Float
  /// size / sample rate: the table index advances by frequency·rateScale a frame
  let rateScale: Float
  /// all the tables, one after the other (range r at r·size)
  let data: [Float]

  init(_ type: WaveType, sampleRate: Float) {
    let size = sampleRate <= 24000 ? 2048 : sampleRate <= 88200 ? 4096 : 16384
    self.size = size
    ranges = Int(Float(3 * log2f_(Float(size))).rounded())
    lowest = sampleRate / Float(size)
    rateScale = Float(size) / sampleRate
    let half = size / 2

    // the coefficients of sin(n·x), as GenerateBasicWaveform has them
    var b = [Float](repeating: 0, count: half)
    let piF = Float.pi
    for n in 1..<half {
      let piFactor = 2 / (Float(n) * piF)
      switch type {
      case .sine: b[n] = n == 1 ? 1 : 0
      case .square: b[n] = n & 1 == 1 ? 2 * piFactor : 0
      case .sawtooth: b[n] = piFactor * (n & 1 == 1 ? 1 : -1)
      case .triangle: b[n] = n & 1 == 1 ? 2 * (piFactor * piFactor) * (((n - 1) >> 1) & 1 == 1 ? -1 : 1) : 0
      }
    }

    let fft = FFTd(size)
    var all = [Float](repeating: 0, count: ranges * size)
    var scale: Float = 0.5
    for r in 0..<ranges {
      let centsToCull = Float(r) * 400
      let cullingScale = Float(F.pow(2, Double(-centsToCull / 1200)))
      let partials = Int(cullingScale * Float(half))
      let keep = Swift.min(half, partials + 1)
      var re = [Double](repeating: 0, count: size), im = re
      if keep > 1 {
        for n in 1..<keep {
          // x[k] = Σ b_n·sin(2π·nk/size): the spectrum -i·b/2 at n and its conjugate at size - n
          im[n] = -Double(b[n]) / 2
          im[size - n] = Double(b[n]) / 2
        }
      }
      fft.transform(&re, &im, inverse: true)
      let base = r * size
      for k in 0..<size { all[base + k] = Float(re[k]) }
      if r == 0 {
        var mx: Float = 0
        for k in 0..<size { mx = Swift.max(mx, Swift.abs(all[k])) }
        if mx != 0 { scale = 1 / mx }
      }
      for k in 0..<size { all[base + k] *= scale }
    }
    data = all
  }

  /// the tables around `frequency` (their offsets in `data`) and how far between them it lies
  @inline(__always) func tables(_ frequency: Float) -> (lower: Int, higher: Int, factor: Float) {
    let f = Swift.abs(frequency)
    let ratio: Float = f > 0 ? f / lowest : 0.5
    let cents = log2f_(ratio) * 1200
    let pitchRange = Swift.min(Swift.max(1 + cents / 400, 0), Float(ranges - 1))
    let i1 = Int(pitchRange)
    let i2 = i1 < ranges - 1 ? i1 + 1 : i1
    return (i2 * size, i1 * size, pitchRange - Float(i1))
  }
}
