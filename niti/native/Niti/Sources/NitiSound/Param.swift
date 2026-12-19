// Param.swift — a value of a node that can follow a timeline (Web Audio's AudioParam), as Chromium computes it
// (third_party/blink/renderer/modules/webaudio/audio_param_handler.cc): its events are kept in time order, and for each
// quantum the values are worked out sample by sample (or once, for a control-rate value) with the same arithmetic,
// float where Chromium has float and double where it has double. Nodes may also feed it at audio rate (an LFO), which
// is added to the timeline's values. setValueCurve and cancelAndHold are not needed by the play's sounds and are left out.

import NitiCore

/// a setTarget is over (and the timeline can be let go of) after this many time constants, or this near its target
let kTimeConstantsToConverge: Float = 10
let kSetTargetThreshold: Float = 4.539992976248485e-05

@inline(__always) func clampToFloat(_ x: Double) -> Float {
  Float(Swift.max(-Double(Float.greatestFiniteMagnitude), Swift.min(Double(Float.greatestFiniteMagnitude), x)))
}
/// 1 - e^(-1/(rate·tau)): how far a setTarget goes towards its target in one step at `rate`
@inline(__always) func discreteTimeConstant(_ tau: Double, _ rate: Double) -> Double { 1 - M.exp(-1 / (rate * tau)) }

func setTargetConverged(_ value: Float, _ target: Float, _ now: Double, _ start: Double, _ tau: Double) -> Bool {
  if now > start + Double(kTimeConstantsToConverge) * tau { return true }
  if target == 0 && Swift.abs(value) < kSetTargetThreshold { return true }
  if target != 0 && Swift.abs(target - value) < kSetTargetThreshold * Swift.abs(value) { return true }
  return false
}

func exponentialRampAt(_ t: Double, _ v1: Float, _ t1: Double, _ v2: Float, _ t2: Double) -> Float {
  if t >= t2 { return v2 }
  if t <= t1 { return v1 }
  if v1.sign != v2.sign || v1 == 0 { return v1 }
  let dt = t2 - t1
  if dt == 0 { return v2 }
  return clampToFloat(Double(v1) * F.pow(Double(v2) / Double(v1), (t - t1) / dt))
}

struct ParamEvent {
  enum Kind { case set, linear, exponential, target }
  var kind: Kind
  var value: Float
  var time: Double
  var tau: Double = 0
  /// the value the param had when a ramp was asked for (it starts from there if nothing comes before it)
  var initial: Float = 0
}

public final class Param {
  unowned let hall: Hall
  let defaultValue: Float, minValue: Float, maxValue: Float
  /// sample-accurate when its node asks so (a-rate); else one value a quantum
  let audioRate: Bool
  var intrinsic: Float
  var events: [ParamEvent] = []
  /// nodes that feed it at audio rate
  var inputs: [Node] = []

  init(_ hall: Hall, _ def: Float, min: Float = -Float.greatestFiniteMagnitude, max: Float = Float.greatestFiniteMagnitude, audioRate: Bool = true) {
    self.hall = hall
    defaultValue = def; minValue = min; maxValue = max
    self.audioRate = audioRate
    intrinsic = def
  }
  @inline(__always) func clamp(_ v: Float) -> Float { Swift.min(Swift.max(v, minValue), maxValue) }

  // ---------- what the sounds ask of it (the main thread's side) ----------

  /// `param.value = v`: the value at once, and a setValueAtTime at the current time
  public var value: Float {
    get { intrinsic }
    set {
      intrinsic = clamp(newValue)
      setValueAtTime(intrinsic, hall.currentTime)
    }
  }
  public func setValueAtTime(_ v: Float, _ t: Double) {
    insert(ParamEvent(kind: .set, value: v, time: Swift.max(t, hall.currentTime)))
  }
  public func linearRampToValueAtTime(_ v: Float, _ t: Double) {
    insert(ParamEvent(kind: .linear, value: v, time: Swift.max(t, hall.currentTime), initial: intrinsic))
  }
  public func exponentialRampToValueAtTime(_ v: Float, _ t: Double) {
    if v == 0 { return }
    insert(ParamEvent(kind: .exponential, value: v, time: Swift.max(t, hall.currentTime), initial: intrinsic))
  }
  /// the time constant goes in as a float (as Chromium takes it: 0.12 and Float(0.12) sound the same there)
  public func setTargetAtTime(_ v: Float, _ t: Double, _ tau0: Double) {
    let start = Swift.max(t, hall.currentTime), tau = Double(Float(tau0))
    if tau == 0 { insert(ParamEvent(kind: .set, value: v, time: start)) } else { insert(ParamEvent(kind: .target, value: v, time: start, tau: tau)) }
  }
  public func cancelScheduledValues(_ t: Double) {
    let at = Swift.max(t, hall.currentTime)
    if let i = events.firstIndex(where: { $0.time >= at }) { events.removeSubrange(i...) }
  }

  func insert(_ e: ParamEvent) {
    // let go of what is over, so a param that is no longer heard does not keep its whole history
    if !events.isEmpty {
      var skipped = 0
      for i in 0..<events.count {
        if isCurrent(events[i], i < events.count - 1 ? events[i + 1] : nil, hall.frame, hall.sampleRate) { break }
        skipped += 1
      }
      if skipped > 0 { removeOld(skipped) }
    }
    if events.isEmpty && (e.kind == .linear || e.kind == .exponential) {
      events.append(ParamEvent(kind: .set, value: e.initial, time: hall.currentTime))
    }
    if events.isEmpty { events.append(e); return }
    var at = events.count
    if events[events.count - 1].time > e.time { at = events.firstIndex { e.time < $0.time } ?? events.count }
    events.insert(e, at: at)
  }
  func removeOld(_ n: Int) {
    if events.count > 1 { events.removeFirst(Swift.min(n, events.count - 1)) }
  }
  func isCurrent(_ e: ParamEvent, _ next: ParamEvent?, _ frame: Int, _ sr: Double) -> Bool {
    guard let n = next else { return true }
    if n.time * sr >= Double(frame) { return true }
    let ef = e.time * sr
    return e.kind == .set && ef <= Double(frame) && Double(frame) < ef + 1
  }

  // ---------- what its node asks of it, once a quantum ----------

  /// the timeline (or an input) is changing it within this quantum
  func hasSampleAccurateValues() -> Bool {
    if !inputs.isEmpty { return true }
    if events.isEmpty { return false }
    let f = Double(hall.frame), sr = hall.sampleRate, end = (f + Double(QUANTUM)) / sr
    let e0 = events[0]
    if e0.time > end && (e0.kind == .target || e0.kind == .set) { return false }
    if events.count >= 2 { return true }
    if e0.kind == .target { return e0.time <= end }
    return !(e0.time < f / sr)
  }
  /// the values of this quantum, one a frame (a-rate), with its inputs added (CalculateSampleAccurateValues)
  func sampleAccurateValues(_ values: UnsafeMutableBufferPointer<Float>) { finalValues(values, audioRate) }
  /// one value for this quantum (FinalValue)
  func finalValue() -> Float {
    var v = intrinsic
    withUnsafeMutablePointer(to: &v) { finalValues(UnsafeMutableBufferPointer(start: $0, count: 1), false) }
    return v
  }
  /// its value for this quantum without its inputs (Value() on the audio thread)
  func valueNow() -> Float {
    var v = intrinsic
    let (has, tv) = valueForContextTime(v)
    if has { v = tv }
    intrinsic = clamp(v)
    return intrinsic
  }

  func finalValues(_ values: UnsafeMutableBufferPointer<Float>, _ sampleAccurate: Bool) {
    if sampleAccurate {
      let sr = hall.sampleRate, start = hall.frame
      intrinsic = clamp(valuesForFrameRange(start, start + values.count, intrinsic, values, sr, sr))
    } else {
      var v = intrinsic
      let (has, tv) = valueForContextTime(v)
      if has { v = tv }
      for i in 0..<values.count { values[i] = v }
      intrinsic = clamp(v)
    }
    if inputs.isEmpty { return }
    let n = sampleAccurate ? values.count : 1
    for node in inputs {
      let b = node.pull(hall.quantum)
      if b.silent { continue }
      if b.channels == 1 {
        b.ch[0].withUnsafeBufferPointer { s in for i in 0..<n { values[i] += s[i] } }
      } else {
        for i in 0..<n { values[i] += 0.5 * (b.ch[0][i] + b.ch[1][i]) }
      }
    }
    if inputs.contains(where: { $0.finished }) { hall.letGo(&inputs) }
    if !sampleAccurate { for i in 1..<values.count { values[i] = values[0] } }
    for i in 0..<values.count {
      if values[i].isNaN { values[i] = defaultValue }
      values[i] = clamp(values[i])
    }
  }

  func valueForContextTime(_ def: Float) -> (Bool, Float) {
    if events.isEmpty || hall.currentTime < events[0].time { return (false, def) }
    var v: Float = 0
    let sr = hall.sampleRate, start = hall.frame
    let r = withUnsafeMutablePointer(to: &v) {
      valuesForFrameRange(start, start + 1, def, UnsafeMutableBufferPointer(start: $0, count: 1), sr, sr / Double(QUANTUM))
    }
    return (true, r)
  }

  func valuesForFrameRange(_ startFrame: Int, _ endFrame: Int, _ def: Float, _ values: UnsafeMutableBufferPointer<Float>,
                           _ sr: Double, _ controlRate: Double) -> Float {
    valuesImpl(startFrame, endFrame, def, values, sr, controlRate)
    for i in 0..<values.count { values[i] = clamp(values[i]) }
    return values[values.count - 1]
  }

  private func fill(_ values: UnsafeMutableBufferPointer<Float>, _ from: Int, _ to: Int, _ v: Float) {
    if from < to { for i in from..<to { values[i] = v } }
  }

  // ValuesForFrameRangeImpl
  private func valuesImpl(_ startFrame: Int, _ endFrame: Int, _ def0: Float, _ values: UnsafeMutableBufferPointer<Float>,
                          _ sr: Double, _ controlRate: Double) {
    var def = def0
    if events.isEmpty || Double(endFrame) / sr <= events[0].time { fill(values, 0, values.count, def); return }
    let n = events.count
    if allInThePast(Double(startFrame) / sr, sr, &def, values) { return }
    // before the first event: the value it had
    var currentFrame = startFrame, writeIndex = 0
    let first = events[0].time
    if first > Double(startFrame) / sr {
      var fillToEnd = endFrame
      let firstFrame = (first * sr).rounded(.up)
      if Double(endFrame) > firstFrame { fillToEnd = Int(firstFrame) }
      let fillTo = Swift.min(fillToEnd - startFrame, values.count)
      fill(values, writeIndex, fillTo, def)
      writeIndex = fillTo
      currentFrame += fillTo
    }
    var value = def
    var skipped = 0
    var i = 0
    while i < n && writeIndex < values.count {
      var event = events[i]
      let next: ParamEvent? = i < n - 1 ? events[i + 1] : nil
      if !isCurrent(event, next, currentFrame, sr) { skipped += 1; i += 1; continue }
      // a setTarget followed by a ramp: the ramp starts where the setTarget has got to
      if event.kind == .target, let nx = next, nx.kind == .linear || nx.kind == .exponential {
        let startTime = Swift.min(Swift.max(Double(currentFrame) / sr, event.time), nx.time)
        if Swift.abs(2 * sr * event.time - 2 * Double(currentFrame) + 1) <= 1 {
          let elapsed = startTime - event.time
          if elapsed > 0 { value = Float(Double(event.value) + (Double(value) - Double(event.value)) * M.exp(-elapsed / event.tau)) }
        } else {
          value = Float(Double(value) + Double(event.value - value) * discreteTimeConstant(event.tau, controlRate))
        }
        events[i] = ParamEvent(kind: .set, value: value, time: startTime)
        event = events[i]
      }
      let value1 = event.value, time1 = event.time
      let value2 = next?.value ?? value1
      let time2 = next?.time ?? (Double(endFrame) / sr + 1)
      let fillToEnd = Double(endFrame) > time2 * sr ? Int((time2 * sr).rounded(.up)) : endFrame
      let fillTo = Swift.max(writeIndex, Swift.min(fillToEnd - startFrame, values.count))
      if next?.kind == .linear {
        (currentFrame, value, writeIndex) = linearRamp(fillTo, time1, time2, value1, value2, sr, values, currentFrame, value, writeIndex)
      } else if next?.kind == .exponential {
        (currentFrame, value, writeIndex) = exponentialRamp(fillTo, time1, time2, value1, value2, sr, values, currentFrame, writeIndex)
      } else {
        switch event.kind {
        case .set, .linear, .exponential:
          currentFrame = fillToEnd
          value = event.value
          fill(values, writeIndex, fillTo, value)
          writeIndex = fillTo
        case .target:
          (currentFrame, value, writeIndex) = setTarget(fillTo, time1, value1, sr, controlRate, fillToEnd, event, values, currentFrame, value, writeIndex)
        }
      }
      i += 1
    }
    if skipped > 0 { removeOld(skipped) }
    fill(values, writeIndex, values.count, value)
  }

  private func allInThePast(_ now: Double, _ sr: Double, _ def: inout Float, _ values: UnsafeMutableBufferPointer<Float>) -> Bool {
    let last = events[events.count - 1]
    guard last.time + 1.5 * Double(QUANTUM) / sr < now else { return false }
    if last.kind == .target {
      if setTargetConverged(def, last.value, now, last.time, last.tau) { def = last.value } else { return false }
    }
    fill(values, 0, values.count, def)
    removeOld(events.count)
    return true
  }

  private func linearRamp(_ fillTo: Int, _ time1: Double, _ time2: Double, _ value1: Float, _ value2: Float, _ sr: Double,
                          _ values: UnsafeMutableBufferPointer<Float>, _ frame0: Int, _ value0: Float, _ w0: Int) -> (Int, Float, Int) {
    let dt = time2 - time1
    let k: Float = dt <= Double(Float.leastNormalMagnitude) ? 0 : Float(1 / dt)
    let delta = value2 - value1
    var frame = frame0, value = value0
    var w = w0
    // Chromium's x86 path: four values at a time, the next four by adding a step in float (so the float sums of the
    // ramp, not its formula, are what is heard)
    if fillTo > w {
      let sampleTime = Swift.min(Swift.max(Double(frame) / sr, time1), time2)
      var lane = SIMD4<Float>(0, 1, 2, 3) * Float(1 / sr)
      lane = lane + Float(sampleTime - time1)
      lane = lane * (k * delta)
      lane = lane + value1
      let inc = Float(4 / sr * Double(k) * Double(delta))
      let trunc = w + ((fillTo - w) / 4) * 4
      frame += trunc - w
      while w < trunc {
        values[w] = lane[0]; values[w + 1] = lane[1]; values[w + 2] = lane[2]; values[w + 3] = lane[3]
        lane = lane + inc
        w += 4
      }
    }
    // (it takes the value last written here, even when it writes nothing more)
    if w >= 1 { value = values[w - 1] }
    while w < fillTo {
      let t = Swift.min(Swift.max(Double(frame) / sr, time1), time2)
      let x = Float((t - time1) * Double(k))
      value = value1 + x * delta
      values[w] = value
      frame += 1
      w += 1
    }
    return (frame, value, fillTo)
  }

  private func exponentialRamp(_ fillTo: Int, _ time1: Double, _ time2: Double, _ value1: Float, _ value2: Float, _ sr: Double,
                               _ values: UnsafeMutableBufferPointer<Float>, _ frame0: Int, _ w0: Int) -> (Int, Float, Int) {
    let count = fillTo - w0
    if value1.sign != value2.sign || value1 == 0 {
      fill(values, w0, fillTo, value1)
      return (frame0 + count, value1, fillTo)
    }
    let dt = time2 - time1
    if dt <= 0 {
      fill(values, w0, fillTo, value2)
      return (frame0 + count, value2, fillTo)
    }
    let multiplier = F.pow(Double(value2) / Double(value1), 1.0 / (dt * sr))
    var end = exponentialRampAt(Swift.min(Swift.max(Double(frame0) / sr, time1), time2), value1, time1, value2, time2)
    var acc = Double(end)
    var w = w0
    while w < fillTo {
      end = clampToFloat(acc)
      acc *= multiplier
      values[w] = end
      w += 1
    }
    let endFrame = frame0 + count
    if Double(endFrame) > time2 * sr - 0.5 { end = value2 }
    return (endFrame, end, fillTo)
  }

  private func setTarget(_ fillTo: Int, _ time1: Double, _ value1: Float, _ sr: Double, _ controlRate: Double, _ fillToEnd: Int,
                         _ event: ParamEvent, _ values: UnsafeMutableBufferPointer<Float>, _ frame0: Int, _ value0: Float,
                         _ w0: Int) -> (Int, Float, Int) {
    let target = value1, tau = event.tau
    let dtc = discreteTimeConstant(tau, controlRate)
    var value = value0, frame = frame0, w = w0
    let rampStart = time1 * sr
    if rampStart <= Double(frame) && Double(frame) < rampStart + 1 {
      let elapsed = Double(frame) / sr - time1
      if elapsed > 0 { value = Float(Double(target) + (Double(value) - Double(target)) * M.exp(-elapsed / tau)) }
    } else {
      value = Float(Double(value) + Double(target - value) * dtc)
    }
    if setTargetConverged(value, target, Double(frame) / sr, time1, tau) {
      frame += fillTo - w
      fill(values, w, fillTo, target)
      w = fillTo
    } else {
      // Chromium's x86 path: four steps at a time from one value, by the step's powers worked out in float
      if fillTo > w {
        let c0 = Float(dtc)
        let c1 = c0 * (2 - c0)
        let c2 = c0 * ((c0 - 3) * c0 + 3)
        let c3 = c0 * (c0 * ((4 - c0) * c0 - 6) + 4)
        let vc = SIMD4<Float>(0, c0, c1, c2)
        let trunc = w + ((fillTo - w) / 4) * 4
        while w < trunc {
          let d = target - value
          let r = SIMD4<Float>(repeating: value) + SIMD4<Float>(repeating: d) * vc
          values[w] = r[0]; values[w + 1] = r[1]; values[w + 2] = r[2]; values[w + 3] = r[3]
          value += d * c3
          w += 4
        }
      }
      var acc = Double(value)
      while w < fillTo {
        values[w] = Float(acc)
        acc += (Double(target) - acc) * dtc
        w += 1
      }
      if w >= 1 { value = values[w - 1] }
      frame = fillToEnd
    }
    return (frame, value, w)
  }
}
