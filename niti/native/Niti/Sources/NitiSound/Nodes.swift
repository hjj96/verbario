// Nodes.swift — the nodes the play's sounds are made of, each as Chromium's Web Audio renders it (the handlers of
// third_party/blink/renderer/modules/webaudio and the kernels of platform/audio): sources that play between start and
// stop (an oscillator reading its wave tables, a buffer of samples), a gain, a biquad filter, a stereo panner. The
// hall's own convolver and compressor are in Room.swift. Float where Chromium has float, double where it has double,
// and on x86 where its kernels are vectorised, the arithmetic of those kernels.

import NitiCore

// MARK: - a source between start and stop

class Source: Node {
  enum State { case unscheduled, scheduled, playing, finished }
  var state = State.unscheduled
  var startTime = 0.0
  /// -1: no stop asked for
  var endTime = -1.0

  init(_ hall: Hall) { super.init(hall, outputs: 1) }

  func start(_ when: Double = 0) {
    guard state == .unscheduled else { return }
    startTime = Swift.max(when, hall.currentTime)
    state = .scheduled
  }
  func stop(_ when: Double = 0) {
    guard state != .unscheduled, state != .finished else { return }
    endTime = Swift.max(0, when)
  }
  func finish() {
    state = .finished
    finished = true
  }

  /// TimeToSampleFrame(t, kRoundUp)
  @inline(__always) func frameOf(_ t: Double) -> Int {
    let f = (t * hall.sampleRate * 1024).rounded() / 1024
    return Int(f.rounded(.up))
  }

  /// UpdateSchedulingInfo: where in this quantum it sounds (from `offset`, for `frames` frames) and, on its first
  /// quantum, how far its start lies between two frames
  func scheduling() -> (offset: Int, frames: Int, startOffset: Double) {
    let q0 = hall.frame, q1 = q0 + QUANTUM
    let startFrame = frameOf(startTime)
    let endFrame = endTime < 0 ? 0 : frameOf(endTime)
    if endTime >= 0 && endFrame <= q0 { finish() }
    if state == .unscheduled || state == .finished || startFrame >= q1 {
      out.zero()
      return (0, 0, 0)
    }
    var startOffset = 0.0
    if state == .scheduled {
      state = .playing
      startOffset = startTime * hall.sampleRate - Double(startFrame)
    }
    let offset = Swift.min(startFrame > q0 ? startFrame - q0 : 0, QUANTUM)
    var frames = QUANTUM - offset
    if frames == 0 {
      out.zero()
      return (offset, 0, startOffset)
    }
    for c in 0..<out.channels { for i in 0..<offset { out.ch[c][i] = 0 } }
    if endTime >= 0 && endFrame >= q0 && endFrame <= q1 {
      if endFrame < q1 {
        let z = endFrame - q0, n = QUANTUM - z
        frames = n > frames ? 0 : frames - n
        for c in 0..<out.channels { for i in z..<QUANTUM { out.ch[c][i] = 0 } }
      }
      finish()
    }
    return (offset, frames, startOffset)
  }
}

// MARK: - oscillator

final class Oscillator: Source {
  static let interpolate2Point: Float = 0.3
  static let interpolate3Point: Float = 0.16

  var type: WaveType = .sine { didSet { wave = hall.wave(type) } }
  private(set) var wave: PeriodicWave
  let frequency: Param
  let detune: Param
  private var vri = 0.0
  private var increments = [Float](repeating: 0, count: QUANTUM)
  private var detunes = [Float](repeating: 0, count: QUANTUM)

  override init(_ hall: Hall) {
    let nyquist = Float(hall.sampleRate / 2)
    frequency = Param(hall, 440, min: -nyquist, max: nyquist)
    detune = Param(hall, 0, min: -153600, max: 153600)
    wave = hall.wave(.sine)
    super.init(hall)
  }

  private var nyquist: Float { Float(hall.sampleRate) / 2 }
  @inline(__always) private func clampFrequency(_ f: Float) -> Float {
    f.isNaN ? nyquist : Swift.min(Swift.max(f, -nyquist), nyquist)
  }

  override func process(_ q: Int) {
    let (offset, frames, startOffset) = scheduling()
    if frames == 0 { return }
    var v = vri
    let rateScale = wave.rateScale
    let sampleAccurate = phaseIncrements()
    var frequency: Float = 0
    if !sampleAccurate {
      frequency = self.frequency.finalValue()
      frequency *= exp2f_(detune.finalValue() / 1200)
      frequency = clampFrequency(frequency)
    }
    var dest = offset, n = frames
    if startOffset > 0 {
      dest += 1
      n -= 1
      v += (1 - startOffset) * Double(frequency) * Double(rateScale)
    } else if startOffset < 0 {
      v = -startOffset * Double(frequency) * Double(rateScale)
    }
    if n > 0 {
      v = out.ch[0].withUnsafeMutableBufferPointer { o in
        let d = UnsafeMutablePointer(o.baseAddress! + dest)
        return sampleAccurate ? processARate(n, d, v) : processKRate(n, d, v)
      }
    }
    vri = v
    out.silent = false
  }

  /// CalculateSampleAccuratePhaseIncrements: the table step of each frame, when the pitch moves within the quantum
  private func phaseIncrements() -> Bool {
    var sampleAccurate = false, frequencyChanges = false
    var finalScale = wave.rateScale
    increments.withUnsafeMutableBufferPointer { inc in
      detunes.withUnsafeMutableBufferPointer { det in
        if frequency.hasSampleAccurateValues() && frequency.audioRate {
          sampleAccurate = true
          frequencyChanges = true
          frequency.sampleAccurateValues(inc)
        } else {
          finalScale *= frequency.finalValue()
        }
        if detune.hasSampleAccurateValues() && detune.audioRate {
          sampleAccurate = true
          let values = frequencyChanges ? det : inc
          detune.sampleAccurateValues(values)
          let k = Float(1.0 / 1200)
          for i in 0..<QUANTUM { values[i] = exp2f_(values[i] * k) }
          if frequencyChanges { for i in 0..<QUANTUM { inc[i] = det[i] * inc[i] } }
        } else {
          finalScale *= exp2f_(detune.finalValue() / 1200)
        }
        if sampleAccurate {
          for i in 0..<QUANTUM { inc[i] = clampFrequency(inc[i]) * finalScale }
        }
      }
    }
    return sampleAccurate
  }

  // DoInterpolation: 2-, 3- or 5-point, by how small the step is
  @inline(__always) private func interpolate(_ vri: Double, _ incr: Float, _ mask: Int, _ factor: Float,
                                             _ t: UnsafePointer<Float>, _ lower: Int, _ higher: Int) -> Float {
    var sl = 0.0, sh = 0.0
    let r0 = Int(UInt32(truncatingIfNeeded: Int(vri)))
    if incr >= Oscillator.interpolate2Point {
      let f = Double(Float(vri) - Float(UInt32(truncatingIfNeeded: r0)))
      let a = r0 & mask, b = (r0 + 1) & mask
      sh = (1 - f) * Double(t[higher + a]) + f * Double(t[higher + b])
      sl = (1 - f) * Double(t[lower + a]) + f * Double(t[lower + b])
    } else if incr >= Oscillator.interpolate3Point {
      let x = vri - Double(r0)
      let a0 = 0.5 * x * (x - 1), a1 = 1 - x * x, a2 = 0.5 * x * (x + 1)
      let i0 = (r0 - 1) & mask, i1 = r0 & mask, i2 = (r0 + 1) & mask
      sl += a0 * Double(t[lower + i0]); sh += a0 * Double(t[higher + i0])
      sl += a1 * Double(t[lower + i1]); sh += a1 * Double(t[higher + i1])
      sl += a2 * Double(t[lower + i2]); sh += a2 * Double(t[higher + i2])
    } else {
      let x = vri - Double(r0), x2 = x * x
      let a0 = x * (x2 - 1) * (x - 2) / 24, a1 = -x * (x - 1) * (x2 - 4) / 6, a2 = (x2 - 1) * (x2 - 4) / 4
      let a3 = -x * (x + 1) * (x2 - 4) / 6, a4 = x * (x2 - 1) * (x + 2) / 24
      let i0 = (r0 - 2) & mask, i1 = (r0 - 1) & mask, i2 = r0 & mask, i3 = (r0 + 1) & mask, i4 = (r0 + 2) & mask
      sl += a0 * Double(t[lower + i0]); sh += a0 * Double(t[higher + i0])
      sl += a1 * Double(t[lower + i1]); sh += a1 * Double(t[higher + i1])
      sl += a2 * Double(t[lower + i2]); sh += a2 * Double(t[higher + i2])
      sl += a3 * Double(t[lower + i3]); sh += a3 * Double(t[higher + i3])
      sl += a4 * Double(t[lower + i4]); sh += a4 * Double(t[higher + i4])
    }
    return Float(Double(1 - factor) * sh + Double(factor) * sl)
  }

  @inline(__always) private func wrap(_ v: Double, _ size: Int, _ inv: Double) -> Double {
    v - (v * inv).rounded(.down) * Double(size)
  }

  /// ProcessKRate: one pitch for the whole quantum
  private func processKRate(_ n: Int, _ d: UnsafeMutablePointer<Float>, _ vri0: Double) -> Double {
    let size = wave.size, inv = 1.0 / Double(size), mask = size - 1
    var frequency = self.frequency.finalValue()
    frequency *= exp2f_(detune.finalValue() / 1200)
    frequency = clampFrequency(frequency)
    let (lower, higher, factor) = wave.tables(frequency)
    let rateScale = wave.rateScale
    let incr = frequency * rateScale
    var v = vri0
    wave.data.withUnsafeBufferPointer { tb in
      let t = tb.baseAddress!
      if incr >= Oscillator.interpolate2Point {
        // the SSE2 kernel: the index of four frames at once, kept in float, then the frames left one by one
        let fSize = Float(size), fInv = 1 / Float(size), incr4 = 4 * incr
        var lane = SIMD4<Float>(Float(v), Float(v + Double(incr)), Float(v + Double(2 * incr)), Float(v + Double(3 * incr)))
        @inline(__always) func wrapF(_ x: Float) -> Float {
          let r = x * fInv
          var f = Int32(r)
          if r < Float(f) { f -= 1 }
          return x - Float(f) * fSize
        }
        for m in 0..<4 { lane[m] = wrapF(lane[m]) }
        var k = 0
        for _ in 0..<(n / 4) {
          for m in 0..<4 {
            let r0 = Int(Int32(lane[m])) & mask, r1 = (r0 + 1) & mask
            let f = lane[m] - Float(r0)
            let s1h = t[higher + r0], s2h = t[higher + r1], s1l = t[lower + r0], s2l = t[lower + r1]
            let sh = s1h + f * (s2h - s1h)
            let sl = s1l + f * (s2l - s1l)
            d[k + m] = sh + factor * (sl - sh)
            lane[m] = wrapF(lane[m] + incr4)
          }
          k += 4
        }
        var w = v + Double(Float(k) * incr)
        w = wrap(w, size, inv)
        while k < n {
          let r = Int(UInt32(truncatingIfNeeded: Int(w)))
          let f = Float(w) - Float(UInt32(truncatingIfNeeded: r))
          let r0 = r & mask, r1 = (r0 + 1) & mask
          let s1h = t[higher + r0], s2h = t[higher + r1], s1l = t[lower + r0], s2l = t[lower + r1]
          let sh = s1h + f * (s2h - s1h)
          let sl = s1l + f * (s2l - s1l)
          d[k] = sh + factor * (sl - sh)
          w += Double(incr)
          w = wrap(w, size, inv)
          k += 1
        }
        v += Double(Float(n) * incr)
        v = wrap(v, size, inv)
      } else {
        for k in 0..<n {
          d[k] = interpolate(v, Swift.abs(incr), mask, factor, t, lower, higher)
          v += Double(incr)
          v = wrap(v, size, inv)
        }
      }
    }
    return v
  }

  /// ProcessARate: a pitch for each frame, four at a time (the SSE2 kernel when all four steps are big)
  private func processARate(_ n: Int, _ d: UnsafeMutablePointer<Float>, _ vri0: Double) -> Double {
    let size = wave.size, inv = 1.0 / Double(size), mask = size - 1
    let rateScale = wave.rateScale, invRateScale = 1 / rateScale
    var v = vri0
    increments.withUnsafeBufferPointer { inc in
      wave.data.withUnsafeBufferPointer { tb in
        let t = tb.baseAddress!
        var k = 0
        for _ in 0..<(n / 4) {
          var big = true
          var lo = SIMD4<Int>(repeating: 0), hi = SIMD4<Int>(repeating: 0), tf = SIMD4<Float>(repeating: 0)
          for m in 0..<4 {
            let p = inc[k + m]
            big = big && Swift.abs(p) >= Oscillator.interpolate2Point
            let w = wave.tables(invRateScale * p)
            lo[m] = w.lower; hi[m] = w.higher; tf[m] = w.factor
          }
          if big {
            var sum = SIMD4<Double>(repeating: 0)
            sum[0] = Double(inc[k])
            for m in 1..<4 { sum[m] = sum[m - 1] + Double(inc[k + m]) }
            let idx = SIMD4<Double>(v, v + sum[0], v + sum[1], v + sum[2])
            for m in 0..<4 {
              let x = idx[m]
              let r = x * inv
              var fl = Int32(r)
              if r < Double(fl) { fl -= 1 }
              let w = x - Double(fl) * Double(size)
              let r0raw = Int(Int32(w))
              let f = Float(w) - Float(Int32(r0raw))
              let r0 = r0raw & mask, r1 = (r0raw + 1) & mask
              let s1h = t[hi[m] + r0], s2h = t[hi[m] + r1], s1l = t[lo[m] + r0], s2l = t[lo[m] + r1]
              let sh = s1h + f * (s2h - s1h)
              let sl = s1l + f * (s2l - s1l)
              d[k + m] = sh + tf[m] * (sl - sh)
            }
            v += sum[3]
            v = wrap(v, size, inv)
          } else {
            for m in 0..<4 {
              d[k + m] = interpolate(v, Swift.abs(inc[k + m]), mask, tf[m], t, lo[m], hi[m])
              v += Double(inc[k + m])
              v = wrap(v, size, inv)
            }
          }
          k += 4
        }
        while k < n {
          let p = inc[k]
          let (lower, higher, factor) = wave.tables(invRateScale * p)
          d[k] = interpolate(v, Swift.abs(p), mask, factor, t, lower, higher)
          v += Double(p)
          v = wrap(v, size, inv)
          k += 1
        }
      }
    }
    return v
  }
}

// MARK: - a buffer of samples, and its player

public final class Buffer {
  let sampleRate: Double
  let channels: [[Float]]
  var length: Int { channels.first?.count ?? 0 }
  init(_ channels: [[Float]], sampleRate: Double) {
    self.channels = channels
    self.sampleRate = sampleRate
  }
}

final class BufferSource: Source {
  var buffer: Buffer? { didSet { out.channels = buffer?.channels.count ?? 1 } }
  var loop = false
  private var at = 0

  // The play's buffers are made at the hall's rate and played at their own speed from a frame (start() at the current
  // time), so Chromium takes its fast path: the samples copied as they are.
  override func process(_ q: Int) {
    guard let b = buffer, b.length > 0 else {
      out.zero()
      if state != .unscheduled { finish() }
      return
    }
    let (offset, frames, _) = scheduling()
    if frames == 0 { return }
    let length = b.length
    var w = offset, left = frames
    if loop && at >= length { at = 0 }
    if !loop && at >= length {
      for c in 0..<out.channels { for i in w..<(offset + frames) { out.ch[c][i] = 0 } }
      finish()
      out.silent = false
      return
    }
    while left > 0 {
      let m = Swift.min(length - at, left)
      for c in 0..<out.channels {
        let src = b.channels[c]
        for i in 0..<m { out.ch[c][w + i] = src[at + i] }
      }
      w += m
      at += m
      left -= m
      if at >= length {
        if !loop {
          for c in 0..<out.channels { for i in w..<(offset + frames) { out.ch[c][i] = 0 } }
          finish()
          break
        }
        at = 0
      }
    }
    out.silent = false
  }
}

// MARK: - gain

final class Gain: Node {
  let gain: Param
  private var values = [Float](repeating: 0, count: QUANTUM)

  init(_ hall: Hall, _ value: Float? = nil) {
    gain = Param(hall, 1)
    super.init(hall)
    if let v = value { gain.value = v }
  }

  override func process(_ q: Int) {
    if orphaned {
      out.zero()
      finished = true
      return
    }
    let input = mixInputs(q)
    out.channels = input.channels
    if input.silent {
      // the input is silent: the output too, but the gain's timeline goes on
      values.withUnsafeMutableBufferPointer { gain.sampleAccurateValues($0) }
      out.zero()
      return
    }
    if gain.hasSampleAccurateValues() && gain.audioRate {
      values.withUnsafeMutableBufferPointer { gain.sampleAccurateValues($0) }
      for c in 0..<out.channels {
        let s = input.channels == out.channels ? c : 0
        for i in 0..<QUANTUM { out.ch[c][i] = input.ch[s][i] * values[i] }
      }
      out.silent = false
      return
    }
    let g = gain.hasSampleAccurateValues() ? gain.finalValue() : gain.valueNow()
    if g == 0 {
      out.zero()
    } else if g == 1 {
      for c in 0..<out.channels { for i in 0..<QUANTUM { out.ch[c][i] = input.ch[c][i] } }
      out.silent = false
    } else {
      for c in 0..<out.channels { for i in 0..<QUANTUM { out.ch[c][i] = input.ch[c][i] * g } }
      out.silent = false
    }
  }
}

// MARK: - biquad filter

final class Biquad: Node {
  enum Kind { case lowpass, highpass, bandpass }
  var type: Kind = .lowpass
  let frequency: Param, Q: Param, gain: Param, detune: Param

  private var b0 = [Double](repeating: 0, count: QUANTUM), b1 = [Double](repeating: 0, count: QUANTUM)
  private var b2 = [Double](repeating: 0, count: QUANTUM), a1 = [Double](repeating: 0, count: QUANTUM)
  private var a2 = [Double](repeating: 0, count: QUANTUM)
  private var perSample = false
  /// x1, x2, y1, y2 of each channel
  private var state = (SIMD4<Double>(repeating: 0), SIMD4<Double>(repeating: 0))
  private var channels = 1
  private var justReset = true
  private var prev = SIMD4<Float>(repeating: .nan)
  private var fv = [Float](repeating: 0, count: QUANTUM), qv = [Float](repeating: 0, count: QUANTUM)
  private var gv = [Float](repeating: 0, count: QUANTUM), dv = [Float](repeating: 0, count: QUANTUM)
  private var tailTime = 0.0
  private var lastNonSilent = -1.0e9

  init(_ hall: Hall) {
    let nyquist = Float(hall.sampleRate / 2)
    frequency = Param(hall, 350, min: 0, max: nyquist)
    Q = Param(hall, 1)
    gain = Param(hall, 0, max: 1541)
    detune = Param(hall, 0, min: -153600, max: 153600)
    super.init(hall)
  }

  private func paramsOnly() {
    fv.withUnsafeMutableBufferPointer { b in
      frequency.sampleAccurateValues(b)
      Q.sampleAccurateValues(b)
      gain.sampleAccurateValues(b)
      detune.sampleAccurateValues(b)
    }
  }

  override func process(_ q: Int) {
    let input = mixInputs(q)
    if input.channels != channels {
      channels = input.channels
      state = (SIMD4<Double>(repeating: 0), SIMD4<Double>(repeating: 0))
      justReset = true
    }
    out.channels = channels
    let now = hall.currentTime
    let silentIn = input.silent
    if silentIn && lastNonSilent + tailTime < now {
      paramsOnly()
      out.zero()
      if inputs.isEmpty && !keep { finished = true }
      return
    }
    if silentIn { for c in 0..<channels { for i in 0..<QUANTUM { input.ch[c][i] = 0 } } }
    coefficients()
    for c in 0..<channels { run(c, input.ch[c]) }
    out.silent = false
    if !silentIn { lastNonSilent = Double(hall.frame + QUANTUM) / hall.sampleRate }
  }

  private func coefficients() {
    var dirty = false, sampleAccurate = false
    if frequency.hasSampleAccurateValues() || Q.hasSampleAccurateValues() || gain.hasSampleAccurateValues()
      || detune.hasSampleAccurateValues() {
      dirty = true
      sampleAccurate = true
    } else if justReset {
      prev = SIMD4<Float>(repeating: .nan)
      dirty = true
      justReset = false
    } else {
      let now = SIMD4<Float>(frequency.finalValue(), Q.finalValue(), gain.finalValue(), detune.finalValue())
      if now[0] != prev[0] || now[1] != prev[1] || now[2] != prev[2] || now[3] != prev[3] {
        dirty = true
        prev = now
      }
    }
    guard dirty else { return }
    let nyquist = 0.5 * hall.sampleRate
    if sampleAccurate {
      fv.withUnsafeMutableBufferPointer { frequency.sampleAccurateValues($0) }
      qv.withUnsafeMutableBufferPointer { Q.sampleAccurateValues($0) }
      gv.withUnsafeMutableBufferPointer { gain.sampleAccurateValues($0) }
      dv.withUnsafeMutableBufferPointer { detune.sampleAccurateValues($0) }
      var constant = true
      for i in 1..<QUANTUM where fv[i] != fv[0] || qv[i] != qv[0] || gv[i] != gv[0] || dv[i] != dv[0] {
        constant = false
        break
      }
      let needed = constant ? 1 : QUANTUM
      perSample = needed > 1
      for k in 0..<needed { set(k, normalize(fv[k], nyquist, dv[k]), Double(qv[k])) }
      tailTime = Swift.min(Swift.max(tailFrame(needed - 1, 30 * hall.sampleRate) / hall.sampleRate, 0), 30)
    } else {
      let f = frequency.finalValue(), qq = Q.finalValue()
      _ = gain.finalValue()
      let d = detune.finalValue()
      perSample = false
      set(0, normalize(f, nyquist, d), Double(qq))
      tailTime = Swift.min(Swift.max(tailFrame(0, 30 * hall.sampleRate) / hall.sampleRate, 0), 30)
    }
  }

  @inline(__always) private func normalize(_ f: Float, _ nyquist: Double, _ detune: Float) -> Double {
    let n = Double(f) / nyquist
    return detune != 0 ? n * F.pow(2, Double(detune / 1200)) : n
  }

  /// 10^x, as biquad.cc's pow10 (through a float exp)
  @inline(__always) private func pow10(_ x: Double) -> Double { Double(expf_(Float(x * 2.302585092994046))) }

  private func setNormalized(_ k: Int, _ b0: Double, _ b1: Double, _ b2: Double, _ a0: Double, _ a1: Double, _ a2: Double) {
    let inv = 1 / a0
    self.b0[k] = b0 * inv
    self.b1[k] = b1 * inv
    self.b2[k] = b2 * inv
    self.a1[k] = a1 * inv
    self.a2[k] = a2 * inv
  }

  private func set(_ k: Int, _ frequency: Double, _ q: Double) {
    switch type {
    case .lowpass, .highpass:
      let cutoff = Swift.min(Swift.max(frequency, 0), 1)
      let low = type == .lowpass
      if cutoff == 1 {
        if low { setNormalized(k, 1, 0, 0, 1, 0, 0) } else { setNormalized(k, 0, 0, 0, 1, 0, 0) }
      } else if cutoff > 0 {
        let resonance = pow10(q / 20)
        let theta = M.PI * cutoff
        let alpha = M.sin(theta) / (2 * resonance)
        let cosw = M.cos(theta)
        let beta = low ? (1 - cosw) / 2 : (1 + cosw) / 2
        setNormalized(k, beta, low ? 2 * beta : -2 * beta, beta, 1 + alpha, -2 * cosw, 1 - alpha)
      } else {
        if low { setNormalized(k, 0, 0, 0, 1, 0, 0) } else { setNormalized(k, 1, 0, 0, 1, 0, 0) }
      }
    case .bandpass:
      let f = Swift.max(0, frequency), qq = Swift.max(0, q)
      if f > 0 && f < 1 {
        let w0 = M.PI * f
        if qq > 0 {
          let alpha = M.sin(w0) / (2 * qq)
          let c = M.cos(w0)
          setNormalized(k, alpha, 0, -alpha, 1 + alpha, -2 * c, 1 - alpha)
        } else {
          setNormalized(k, 1, 0, 0, 1, 0, 0)
        }
      } else {
        setNormalized(k, 0, 0, 0, 1, 0, 0)
      }
    }
  }

  /// how many frames its ringing lasts above 1/32768 (BiquadCoefficients::TailFrame)
  private func tailFrame(_ k: Int, _ maxFrame: Double) -> Double {
    let eps = 1 / 32768.0
    let a1 = self.a1[k], a2 = self.a2[k], b0 = self.b0[k], b1 = self.b1[k], b2 = self.b2[k]
    if !a1.isFinite || !a2.isFinite || !b0.isFinite || !b1.isFinite || !b2.isFinite { return 0 }
    let discrim = a1 * a1 - 4 * a2
    if discrim > 0 {
      let rplus = (-a1 + discrim.squareRoot()) / 2, rminus = (-a1 - discrim.squareRoot()) / 2
      let r1 = Swift.abs(rplus) >= Swift.abs(rminus) ? rplus : rminus
      let r2 = a2 / r1
      let c1 = (b0 * r1 * r1 + b1 * r1 + b2) / (r2 - r1)
      let c2 = (b0 * r2 * r2 + b1 * r2 + b2) / (r2 - r1)
      return Swift.max(1 + F.log(eps / (Swift.abs(c1) + Swift.abs(c2))) / F.log(Swift.abs(r1)), 0)
    } else if discrim < 0 {
      let x = -a1 / 2, y = (-discrim).squareRoot() / 2
      let r = (x * x + y * y).squareRoot()
      if r == 1 { return maxFrame }
      // |b0·z² + b1·z + b2| / |z̄ - z| at the two conjugate poles z = x ± iy (both the same)
      let re = b0 * (x * x - y * y) + b1 * x + b2, im = b0 * 2 * x * y + b1 * y
      let c = (re * re + im * im).squareRoot() / (2 * y)
      if c == 0 { return 0 }
      return 1 + F.log(eps / (2 * c)) / F.log(r)
    } else {
      let r = -a1 / 2
      if r == 0 { return 2 }
      if Swift.abs(r) >= 1 { return .infinity }
      // a repeated pole (never met by the play's filters): its slow envelope, k·r^k, read off generously
      return Swift.min(maxFrame, 1 + F.log(eps) / F.log(Swift.abs(r)) * 2)
    }
  }

  private func run(_ c: Int, _ x: [Float]) {
    let st = c == 0 ? state.0 : state.1
    var x1 = st[0], x2 = st[1], y1 = st[2], y2 = st[3]
    if perSample {
      for k in 0..<QUANTUM {
        let xk = x[k]
        let y = Float(b0[k] * Double(xk) + b1[k] * x1 + b2[k] * x2 - a1[k] * y1 - a2[k] * y2)
        out.ch[c][k] = y
        x2 = x1; x1 = Double(xk); y2 = y1; y1 = Double(y)
      }
    } else {
      let c0 = b0[0], c1 = b1[0], c2 = b2[0], d1 = a1[0], d2 = a2[0]
      for k in 0..<QUANTUM {
        let xk = x[k]
        let y = Float(c0 * Double(xk) + c1 * x1 + c2 * x2 - d1 * y1 - d2 * y2)
        out.ch[c][k] = y
        x2 = x1; x1 = Double(xk); y2 = y1; y1 = Double(y)
      }
    }
    @inline(__always) func flush(_ v: Double) -> Double { Swift.abs(Float(v)) < Float.leastNormalMagnitude ? 0 : v }
    let next = SIMD4<Double>(flush(x1), flush(x2), flush(y1), flush(y2))
    if c == 0 { state.0 = next } else { state.1 = next }
  }
}

// MARK: - stereo panner

final class Panner: Node {
  let pan: Param
  private var values = [Float](repeating: 0, count: QUANTUM)
  static let piOverTwo = 1.5707963267948966

  init(_ hall: Hall) {
    pan = Param(hall, 0, min: -1, max: 1)
    super.init(hall, outputs: 2, mix: .clampedMax)
  }

  override func process(_ q: Int) {
    if orphaned {
      out.zero()
      finished = true
      return
    }
    let input = mixInputs(q)
    if input.silent {
      values.withUnsafeMutableBufferPointer { pan.sampleAccurateValues($0) }
      out.zero()
      return
    }
    let mono = input.channels == 1
    let l = input.ch[0], r = mono ? input.ch[0] : input.ch[1]
    if pan.hasSampleAccurateValues() && pan.audioRate {
      values.withUnsafeMutableBufferPointer { pan.sampleAccurateValues($0) }
      for i in 0..<QUANTUM {
        let p = Swift.min(Swift.max(Double(values[i]), -1), 1)
        if mono {
          let a = (p * 0.5 + 0.5) * Panner.piOverTwo
          out.ch[0][i] = Float(Double(l[i]) * M.cos(a))
          out.ch[1][i] = Float(Double(l[i]) * M.sin(a))
        } else {
          let a = (p <= 0 ? p + 1 : p) * Panner.piOverTwo
          let gl = M.cos(a), gr = M.sin(a)
          if p <= 0 {
            out.ch[0][i] = Float(Double(l[i]) + Double(r[i]) * gl)
            out.ch[1][i] = Float(Double(r[i]) * gr)
          } else {
            out.ch[0][i] = Float(Double(l[i]) * gl)
            out.ch[1][i] = Float(Double(r[i]) + Double(l[i]) * gr)
          }
        }
      }
    } else {
      let v = pan.hasSampleAccurateValues() ? pan.finalValue() : pan.valueNow()
      let p = Swift.min(Swift.max(v, -1), 1)
      if mono {
        let a = (Double(p) * 0.5 + 0.5) * Panner.piOverTwo
        let gl = Float(M.cos(a)), gr = Float(M.sin(a))
        for i in 0..<QUANTUM {
          out.ch[1][i] = l[i] * gr
          out.ch[0][i] = l[i] * gl
        }
      } else {
        let a = Double(p <= 0 ? p + 1 : p) * Panner.piOverTwo
        let gl = Float(M.cos(a)), gr = Float(M.sin(a))
        for i in 0..<QUANTUM {
          if p <= 0 {
            out.ch[0][i] = l[i] + r[i] * gl
            out.ch[1][i] = r[i] * gr
          } else {
            out.ch[1][i] = r[i] + l[i] * gr
            out.ch[0][i] = l[i] * gl
          }
        }
      }
    }
    out.silent = false
  }
}
