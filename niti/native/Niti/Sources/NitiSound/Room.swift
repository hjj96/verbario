// Room.swift — what makes the hall a hall: its echo (a convolver with the answer of the room to a clap) and the
// compressor that every sound passes through on its way out, as Chromium's ConvolverNode and DynamicsCompressorNode
// render them (third_party/blink/renderer/platform/audio/reverb.cc and dynamics_compressor.cc).
//
// The convolution is the same sum as Chromium's but computed differently: in blocks of 512 frames, each block of the
// answer from its 512th frame on multiplied in the frequency domain with the spectra of the last blocks of what was
// sent in (uniformly partitioned overlap-save). What a block of input makes there is heard only from the next block on,
// so nothing is late, as in Chromium; the first 512 frames of the answer, which act at once, are summed directly (the
// hall's answer starts with 18 ms of silence, the gap before the first reflection, so for it there is nothing to sum).
// When nothing has been sent in for the length of the answer the work stops.

import NitiCore

final class Convolver: Node {
  private let block: Int, parts: Int, bins: Int
  private let fft: FFTf
  /// the spectra of the answer's blocks: [channel][part·bins + k]
  private var hRe: [[Float]] = [], hIm: [[Float]] = []
  /// the spectra of the last `parts` segments of the input (a ring), and which of them are silent
  private var xRe: [[Float]] = [[], []], xIm: [[Float]] = [[], []]
  private var xZero: [[Bool]] = [[], []]
  private var ring = 0
  /// the last two blocks of input, per channel; whether the previous block was silent
  private var seg: [[Float]] = [[], []]
  private var prevZero = [true, true], curZero = [true, true]
  private var fill = 0
  /// the block heard now
  private var outBlock: [[Float]] = [[], []]
  private var outZero = true
  private var accRe: [Float] = [], accIm: [Float] = []
  /// the answer's first block, scaled, from its first sounding frame (`headFrom`); empty if it is silent
  private var head: [[Float]] = [[], []]
  private var headFrom = 0

  /// `ir`: the answer of the room (one or two channels), normalised as Chromium does
  init(_ hall: Hall, _ ir: Buffer) {
    let b = 512
    block = b
    bins = b + 1
    let length = ir.length
    parts = Swift.max(1, (length - b + b - 1) / b)
    fft = FFTf(2 * b)
    super.init(hall, outputs: 2, mix: .clampedMax)
    keep = true

    let scale = Convolver.normalisation(ir)
    var silentFor = b
    for h in ir.channels { silentFor = Swift.min(silentFor, h.firstIndex { $0 != 0 } ?? b) }
    headFrom = silentFor
    for c in 0..<2 {
      let h = ir.channels[Swift.min(c, ir.channels.count - 1)]
      if headFrom < b {
        head[c] = (0..<b).map { $0 < length ? h[$0] * scale : 0 }
      }
      var re = [Float](repeating: 0, count: parts * bins), im = re
      for p in 0..<parts {
        for i in 0..<(2 * b) {
          let j = b + p * b + i
          fft.re[i] = i < b && j < length ? h[j] : 0
          fft.im[i] = 0
        }
        fft.transform(inverse: false)
        for k in 0..<bins {
          re[p * bins + k] = fft.re[k] * scale
          im[p * bins + k] = fft.im[k] * scale
        }
      }
      hRe.append(re)
      hIm.append(im)
    }
    for c in 0..<2 {
      xRe[c] = [Float](repeating: 0, count: parts * bins)
      xIm[c] = xRe[c]
      xZero[c] = [Bool](repeating: true, count: parts)
      seg[c] = [Float](repeating: 0, count: 2 * b)
      outBlock[c] = [Float](repeating: 0, count: b)
    }
    accRe = [Float](repeating: 0, count: bins)
    accIm = accRe
  }

  /// Reverb's CalculateNormalizationScale: the answer brought to a calibrated loudness (its sum of squares taken in
  /// eight float lanes, as Chromium's AVX kernel does)
  static func normalisation(_ ir: Buffer) -> Float {
    var power: Float = 0
    for ch in ir.channels {
      var lanes = [Float](repeating: 0, count: 8)
      let n8 = ch.count / 8 * 8
      for i in 0..<n8 { lanes[i & 7] += ch[i] * ch[i] }
      var sum: Float = 0
      for v in lanes { sum += v }
      for i in n8..<ch.count { sum += ch[i] * ch[i] }
      power += sum
    }
    power = (power / Float(ir.channels.count * ir.length)).squareRoot()
    if !power.isFinite || power < 0.000125 { power = 0.000125 }
    var scale = 1 / power
    scale *= powf_(10, -58 * 0.05)
    scale *= 44100 / Float(ir.sampleRate)
    return scale
  }

  override func process(_ q: Int) {
    let input = mixInputs(q)
    let stereoIn = input.channels == 2
    // what is heard now
    let at = fill
    if outZero {
      out.zero()
    } else {
      for c in 0..<2 { for i in 0..<QUANTUM { out.ch[c][i] = outBlock[c][at + i] } }
      out.silent = false
    }
    // what comes in
    for c in 0..<(stereoIn ? 2 : 1) {
      if input.silent {
        for i in 0..<QUANTUM { seg[c][block + at + i] = 0 }
      } else {
        for i in 0..<QUANTUM {
          let v = input.ch[c][i]
          seg[c][block + at + i] = v
          if v != 0 { curZero[c] = false }
        }
      }
    }
    if !stereoIn {
      for i in 0..<QUANTUM { seg[1][block + at + i] = 0 }
    }
    // the answer's first block, at once
    if headFrom < block {
      for c in 0..<2 {
        let src = stereoIn ? c : 0
        for i in 0..<QUANTUM {
          let n = block + at + i
          var acc: Float = 0
          for j in headFrom..<block { acc += head[c][j] * seg[src][n - j] }
          out.ch[c][i] += acc
        }
      }
      out.silent = false
    }
    fill += QUANTUM
    if fill == block { nextBlock(stereoIn ? 2 : 1) }
  }

  private func nextBlock(_ inChannels: Int) {
    fill = 0
    ring = (ring + 1) % parts
    let b = block, n = 2 * b
    for c in 0..<inChannels {
      let zero = prevZero[c] && curZero[c]
      xZero[c][ring] = zero
      if !zero {
        for i in 0..<n { fft.re[i] = seg[c][i]; fft.im[i] = 0 }
        fft.transform(inverse: false)
        let base = ring * bins
        for k in 0..<bins { xRe[c][base + k] = fft.re[k]; xIm[c][base + k] = fft.im[k] }
      }
      prevZero[c] = curZero[c]
      curZero[c] = true
      for i in 0..<b { seg[c][i] = seg[c][b + i] }
    }
    if inChannels == 1 { xZero[1][ring] = true }

    // the two outputs at once: one inverse FFT of L + i·R
    var any = false
    for i in 0..<n { fft.re[i] = 0; fft.im[i] = 0 }
    for c in 0..<2 {
      let src = inChannels == 2 ? c : 0
      for k in 0..<bins { accRe[k] = 0; accIm[k] = 0 }
      var used = false
      for p in 0..<parts {
        let slot = (ring - p + parts) % parts
        if xZero[src][slot] { continue }
        used = true
        let xb = slot * bins, hb = p * bins
        xRe[src].withUnsafeBufferPointer { xr in
          xIm[src].withUnsafeBufferPointer { xi in
            hRe[c].withUnsafeBufferPointer { hr in
              hIm[c].withUnsafeBufferPointer { hi in
                accRe.withUnsafeMutableBufferPointer { ar in
                  accIm.withUnsafeMutableBufferPointer { ai in
                    for k in 0..<bins {
                      let a = xr[xb + k], bb = xi[xb + k], cc = hr[hb + k], d = hi[hb + k]
                      ar[k] += a * cc - bb * d
                      ai[k] += a * d + bb * cc
                    }
                  }
                }
              }
            }
          }
        }
      }
      if !used { continue }
      any = true
      // Y_c over the whole circle (conjugate symmetric), added as L + i·R
      for k in 0..<n {
        let r: Float, m: Float
        if k < bins { r = accRe[k]; m = accIm[k] } else { r = accRe[n - k]; m = -accIm[n - k] }
        if c == 0 { fft.re[k] += r; fft.im[k] += m } else { fft.re[k] -= m; fft.im[k] += r }
      }
    }
    outZero = !any
    if any {
      fft.transform(inverse: true)
      let k = 1 / Float(n)
      for i in 0..<b {
        outBlock[0][i] = fft.re[b + i] * k
        outBlock[1][i] = fft.im[b + i] * k
      }
    }
  }
}

// MARK: - the compressor at the door of the hall

final class Compressor: Node {
  let threshold: Param, knee: Param, ratio: Param, attack: Param, release: Param

  static let piOverTwo: Float = 1.5707964
  static let releaseZone1: Float = 0.09, releaseZone2: Float = 0.16, releaseZone3: Float = 0.42,
    releaseZone4: Float = 0.98
  static let aBase: Float = 0.9999999999999998 * releaseZone1 + 1.8432219684323923e-16 * releaseZone2
    - 1.9373394351676423e-16 * releaseZone3 + 8.824516011816245e-18 * releaseZone4
  static let bBase: Float = -1.5788320352845888 * releaseZone1 + 2.3305837032074286 * releaseZone2
    - 0.9141194204840429 * releaseZone3 + 0.1623677525612032 * releaseZone4
  static let cBase: Float = 0.5334142869106424 * releaseZone1 - 1.272736789213631 * releaseZone2
    + 0.9258856042207512 * releaseZone3 - 0.18656310191776226 * releaseZone4
  static let dBase: Float = 0.08783463138207234 * releaseZone1 - 0.1694162967925622 * releaseZone2
    + 0.08588057951595272 * releaseZone3 - 0.00429891410546283 * releaseZone4
  static let eBase: Float = -0.042416883008123074 * releaseZone1 + 0.1115693827987602 * releaseZone2
    - 0.09764676325265872 * releaseZone3 + 0.028494263462021576 * releaseZone4

  private var detectorAverage: Float = 0
  private var compressorGain: Float = 1
  private var maxAttackDiff: Float = -1
  private var delay: [[Float]] = [[Float](repeating: 0, count: 1024), [Float](repeating: 0, count: 1024)]
  private var readIndex = 0, writeIndex = 0
  private let preDelayFrames: Int
  // the static curve
  private var dbThreshold: Float = -1, linearThreshold: Float = -1, dbKnee: Float = -1, ratioV: Float = -1
  private var slope: Float = -1, dbKneeThreshold: Float = -1, kneeThreshold: Float = -1, dbYKneeThreshold: Float = -1
  private var kneeK: Float = -1
  private var lastNonSilent = -1.0e9

  init(_ hall: Hall) {
    threshold = Param(hall, -24, min: -100, max: 0, audioRate: false)
    knee = Param(hall, 30, min: 0, max: 40, audioRate: false)
    ratio = Param(hall, 12, min: 1, max: 20, audioRate: false)
    attack = Param(hall, 0.003, min: 0, max: 1, audioRate: false)
    release = Param(hall, 0.25, min: 0, max: 1, audioRate: false)
    preDelayFrames = Swift.min(Int(Float(0.006) * Float(hall.sampleRate)), 1023)
    super.init(hall, outputs: 2, mix: .clampedMax)
    keep = true
    writeIndex = preDelayFrames
  }

  @inline(__always) private func kneeCurve(_ x: Float, _ k: Float) -> Float {
    if x < linearThreshold { return x }
    return linearThreshold + (1 - Float(M.exp(Double(-k * (x - linearThreshold))))) / k
  }
  @inline(__always) private func saturate(_ x: Float, _ k: Float) -> Float {
    if x < kneeThreshold { return kneeCurve(x, k) }
    let dbX = linearToDecibels(x)
    let dbY = dbYKneeThreshold + slope * (dbX - dbKneeThreshold)
    return decibelsToLinear(dbY)
  }
  private func kAtSlope(_ desired: Float) -> Float {
    let dbX = dbThreshold + dbKnee
    let x = decibelsToLinear(dbX)
    var x2: Float = 1, dbX2: Float = 0
    if !(x < linearThreshold) {
      x2 = Float(Double(x) * 1.001)
      dbX2 = linearToDecibels(x2)
    }
    var minK: Float = 0.1, maxK: Float = 10000, k: Float = 5, slope: Float = 1
    for _ in 0..<15 {
      if !(x < linearThreshold) {
        let dbY = linearToDecibels(kneeCurve(x, k))
        let dbY2 = linearToDecibels(kneeCurve(x2, k))
        slope = (dbY2 - dbY) / (dbX2 - dbX)
      }
      if slope < desired { maxK = k } else { minK = k }
      k = (minK * maxK).squareRoot()
    }
    return k
  }
  private func staticCurve(_ t: Float, _ kn: Float, _ r: Float) -> Float {
    if t != dbThreshold || kn != dbKnee || r != ratioV {
      dbThreshold = t
      linearThreshold = decibelsToLinear(t)
      dbKnee = kn
      ratioV = r
      slope = 1 / r
      let k = kAtSlope(1 / r)
      dbKneeThreshold = t + kn
      kneeThreshold = decibelsToLinear(dbKneeThreshold)
      dbYKneeThreshold = linearToDecibels(kneeCurve(kneeThreshold, k))
      kneeK = k
    }
    return kneeK
  }

  override func process(_ q: Int) {
    let input = mixInputs(q)
    let now = hall.currentTime
    let latency = Double(preDelayFrames) / hall.sampleRate, tail = 5 * 0.325
    if input.silent && lastNonSilent + latency + tail < now {
      out.zero()
      return
    }
    if !input.silent { lastNonSilent = Double(hall.frame + QUANTUM) / hall.sampleRate }
    let t = threshold.finalValue(), kn = knee.finalValue(), r = ratio.finalValue()
    let attackTime = attack.finalValue(), releaseTime = release.finalValue()
    let sampleRate = Float(hall.sampleRate)
    let k = staticCurve(t, kn, r)
    let linearPostGain = powf_(1 / saturate(1, k), 0.6)
    let attackFrames = Swift.max(Float(0.001), attackTime) * sampleRate
    let releaseFrames = sampleRate * releaseTime
    let satReleaseFrames = Float(0.0025) * sampleRate
    let a = releaseFrames * Compressor.aBase, b = releaseFrames * Compressor.bBase
    let c = releaseFrames * Compressor.cBase, d = releaseFrames * Compressor.dBase
    let e = releaseFrames * Compressor.eBase
    let silent = input.silent
    let srcChannels = input.channels

    var frame = 0
    while frame < QUANTUM {
      if !detectorAverage.isFinite { detectorAverage = 1 }
      let desiredGain = detectorAverage
      let scaledDesiredGain = asinf_(desiredGain) / Compressor.piOverTwo
      var envelopeRate: Float = 0
      let isReleasing = scaledDesiredGain > compressorGain
      var dbDiff: Float
      if scaledDesiredGain == 0 {
        dbDiff = isReleasing ? -1 : 1
      } else {
        dbDiff = linearToDecibels(compressorGain / scaledDesiredGain)
      }
      if isReleasing {
        maxAttackDiff = -1
        if !dbDiff.isFinite { dbDiff = -1 }
        var x = dbDiff
        x = Swift.min(Swift.max(x, -12), 0)
        x = 0.25 * (x + 12)
        let x2 = x * x, x3 = x2 * x, x4 = x2 * x2
        let releaseFramesNow = a + b * x + c * x2 + d * x3 + e * x4
        let dbPerFrame = 5 / releaseFramesNow
        envelopeRate = decibelsToLinear(dbPerFrame)
      } else {
        if !dbDiff.isFinite { dbDiff = 1 }
        if maxAttackDiff == -1 || maxAttackDiff < dbDiff { maxAttackDiff = dbDiff }
        let effAttenDiff = Swift.max(0.5, maxAttackDiff)
        let x = 0.25 / effAttenDiff
        envelopeRate = 1 - powf_(x, 1 / attackFrames)
      }
      var ri = readIndex, wi = writeIndex
      var avg = detectorAverage, gain = compressorGain
      let loopFrames = Swift.min(32, QUANTUM - frame)
      for _ in 0..<loopFrames {
        var compressorInput: Float = 0
        for j in 0..<2 {
          let u: Float = silent ? 0 : input.ch[srcChannels > j ? j : 0][frame]
          delay[j][wi] = u
          let au = u > 0 ? u : -u
          if compressorInput < au { compressorInput = au }
        }
        let absInput = compressorInput > 0 ? compressorInput : -compressorInput
        let shaped = saturate(absInput, k)
        let attenuation: Float = absInput <= 0.0001 ? 1 : shaped / absInput
        let dbAttenuation = Swift.max(2, -linearToDecibels(attenuation))
        let dbPerFrame = dbAttenuation / satReleaseFrames
        let satReleaseRate = decibelsToLinear(dbPerFrame) - 1
        let rate: Float = attenuation > avg ? satReleaseRate : 1
        avg += (attenuation - avg) * rate
        avg = Swift.min(1, avg)
        if !avg.isFinite { avg = 1 }
        if envelopeRate < 1 {
          gain += (scaledDesiredGain - gain) * envelopeRate
        } else {
          gain *= envelopeRate
          gain = Swift.min(1, gain)
        }
        let postWarp = Float(M.sin(Double(Compressor.piOverTwo * gain)))
        let total = linearPostGain * postWarp
        out.ch[0][frame] = delay[0][ri] * total
        out.ch[1][frame] = delay[1][ri] * total
        frame += 1
        ri = (ri + 1) & 1023
        wi = (wi + 1) & 1023
      }
      readIndex = ri
      writeIndex = wi
      detectorAverage = Swift.abs(avg) < Float.leastNormalMagnitude ? 0 : avg
      compressorGain = Swift.abs(gain) < Float.leastNormalMagnitude ? 0 : gain
    }
    out.silent = false
  }
}
