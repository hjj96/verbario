// Sound.swift — the sounds of the play: ui.js's Sound, line for line, on the hall of Hall.swift. Everything is
// synthesised, as on the web: plucked strings (Karplus-Strong buffers), tones with gliding pitch, filtered noise, a
// music box, the curtain's rush of cloth, the low air of a full house, a drone under each act; each sound panned to
// where it happens on the stage and sent, by its own measure, into the echo of the hall. The stage says what sounds
// (Stage.onSound: a name and the numbers ui.js would pass); the host hands the cue to play() and asks the hall for frames.

import NitiCore

/// a note's name ('G4', 'C#5', 'Bb3') as a frequency, as ui.js computes it (Math.pow is fdlibm's)
func hz(_ name: String) -> Double {
  let semi: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
  let c = Array(name)
  guard c.count == 2 || c.count == 3, let s = semi[c[0]], let oct = c.last?.wholeNumberValue, c.last!.isASCII else { return 440 }
  var acc = 0
  if c.count == 3 { if c[1] == "#" { acc = 1 } else if c[1] == "b" { acc = -1 } else { return 440 } }
  let midi = (oct + 1) * 12 + s + acc
  return 440 * F.pow(2, Double(midi - 69) / 12)
}

/// JS truthiness of a number that may be missing (`vol || 0.55`)
@inline(__always) private func or(_ a: Double?, _ d: Double) -> Double {
  if let a = a, a != 0, !a.isNaN { return a }
  return d
}
@inline(__always) private func truthy(_ a: Double?) -> Bool { if let a = a { return a != 0 && !a.isNaN }; return false }

public final class Sound {
  public let hall: Hall
  /// the numbers that make the sounds differ a little each time (Math.random on the web)
  public var random: () -> Double
  private let master: Gain
  private let compressor: Compressor
  private var noise: Buffer!, steady: Buffer!
  private var verbIn: Gain?
  private var cache: [Int: Buffer] = [:], rcache: [Int: Buffer] = [:]
  // G major pentatonic, low to high: a short string sings higher
  static let SCALE = [196.0, 220.0, 246.94, 293.66, 329.63, 392.0, 440.0, 493.88, 587.33, 659.25, 783.99]
  private struct Drone { let g: Gain, o1: Oscillator, o2: Oscillator, lfo: Oscillator }
  private var droneNodes: Drone? = nil, droneKey: [String]? = nil
  private final class Loop { let src: BufferSource, f: Biquad, g: Gain; var on = false, down = false
    init(_ src: BufferSource, _ f: Biquad, _ g: Gain) { self.src = src; self.f = f; self.g = g } }
  private var pourN: Loop? = nil, trickleN: Loop? = nil

  /// the hall at `sampleRate`, with its echo and the faint air of the house already in it (init in ui.js: the noises
  /// are drawn from `random` in the same order as there)
  /// (`echo: false` leaves the echo of the hall out, as ui.js does when it cannot make a convolver: for tests)
  public init(sampleRate: Double, muted: Bool = false, echo: Bool = true,
              random: @escaping () -> Double = { Double.random(in: 0..<1) }) {
    hall = Hall(sampleRate: sampleRate)
    self.random = random
    for w in [WaveType.sine, .square, .sawtooth, .triangle] { _ = hall.wave(w) }
    master = Gain(hall)
    master.keep = true
    master.gain.value = muted ? 0 : 0.6
    compressor = Compressor(hall)
    master.connect(compressor)
    hall.destination = compressor
    let sr = sampleRate
    let len = Int((sr * 0.25).rounded(.down))
    var d = [Float](repeating: 0, count: len)
    for i in 0..<len { d[i] = Float((random() * 2 - 1) * (1 - Double(i) / Double(len))) }
    noise = Buffer([d], sampleRate: sr)
    // a steady noise for whatever runs on (pouring water)
    let l2 = Int((sr * 1.5).rounded(.down))
    var d2 = [Float](repeating: 0, count: l2)
    for i in 0..<l2 { d2[i] = Float(random() * 2 - 1) }
    steady = Buffer([d2], sampleRate: sr)
    // the hall: every sound is heard in a large quiet room, a little way off
    if echo {
      let verb = Convolver(hall, hallIR()), wet = Gain(hall, 0.9)
      wet.keep = true
      let vi = Gain(hall)
      vi.keep = true
      vi.connect(verb); verb.connect(wet); wet.connect(master)
      verbIn = vi
    }
    roomTone()
  }

  // MARK: - what the stage says

  /// plays the sound `name` of ui.js with its arguments (nil where ui.js passes null) and notes
  public func play(_ name: String, _ args: [Double?] = [], notes: [String] = []) {
    // a number that is not a number makes ui.js throw part way (an AudioParam refuses it): no sound
    if args.contains(where: { $0.map { !$0.isFinite } ?? false }) { return }
    func a(_ i: Int) -> Double? { i < args.count ? args[i] : nil }
    // what runs on is only touched when it changes (the stage says it every frame)
    if name == "pour" {
      let on = truthy(a(0)), down = truthy(a(1))
      if pourN == nil ? !on : (pourN!.on == on && pourN!.down == down) { return }
    }
    if name == "trickle" {
      let on = truthy(a(0))
      if trickleN == nil ? !on : trickleN!.on == on { return }
    }
    if name == "drone" && droneKey == notes && droneNodes != nil { return }
    // the plucked strings are made before the audio thread is kept out
    switch name {
    case "pluck": if let l = a(0) { _ = ks(noteOf(l)) }
    case "unpluck": if let l = a(0) { _ = ksRev(noteOf(l)) }
    case "pluckHz": if let f = a(0) { _ = ks(f) }
    case "unpluckHz": if let f = a(0) { _ = ksRev(f) }
    case "snap": _ = ks(or(a(1), 987.77))
    case "caught": _ = ks(65.41)
    default: break
    }
    let dead = hall.locked { () -> [AnyObject] in
      cue(name, a, notes)
      return hall.sweep()
    }
    _ = dead  // freed here, not on the audio thread
  }

  public func setMuted(_ m: Bool) {
    hall.locked { master.gain.setTargetAtTime(m ? 0 : 0.6, hall.currentTime, 0.04) }
  }

  /// plays a cue; a number ui.js needs and is not given makes no sound (there it would be NaN, which an AudioParam
  /// refuses or a string turns to silence)
  private func cue(_ name: String, _ a: (Int) -> Double?, _ notes: [String]) {
    switch name {
    case "pluck": if let l = a(0) { pluck(l, a(1)) }
    case "unpluck": if let l = a(0) { unpluck(l, a(1)) }
    case "pluckHz": if let f = a(0) { pluckHz(f, a(1), a(2)) }
    case "unpluckHz": if let f = a(0) { unpluckHz(f, a(1)) }
    case "drone": drone(notes)
    case "chord": chord(notes)
    case "arp": arp(notes)
    case "musicBox": musicBox(notes)
    case "lights": lights()
    case "rewind": if let d = a(0) { rewind(d) }
    case "chime": if let n = a(0) { chime(n) }
    case "thud": if let v = a(0) { thud(v, a(1)) }
    case "boing": boing(a(0))
    case "tink": tink(a(0))
    case "shatter": shatter(a(0))
    case "clink": if let k = a(1) { clink(a(0), k) }
    case "tick": tick(a(0))
    case "save": save()
    case "fail": fail()
    case "win": win()
    case "snap": snap(a(0), a(1))
    case "curtain": curtain(truthy(a(0)))
    case "motif": motif(a(0), a(1))
    case "boom": boom(a(0))
    case "tug": tug(a(0))
    case "caught": caught(a(0))
    case "splash": if let v = a(0) { splash(v, a(1)) }
    case "pour": pour(truthy(a(0)), truthy(a(1)))
    case "whoosh": whoosh(a(0) ?? 0, a(1) ?? 0)
    case "hoop": hoop(a(0))
    case "clasp": clasp(a(0), a(1))
    case "pop": pop(a(0))
    case "trickle": trickle(truthy(a(0)))
    case "creak": creak(a(0), a(1), a(2))
    default: break
    }
  }

  // MARK: - the hall

  // the answer of the hall to a clap: a short gap, a few early reflections off the walls, then a tail that darkens as
  // it dies away (about two seconds); each ear hears it a little differently
  private func hallIR() -> Buffer {
    let sr = hall.sampleRate, len = Int((sr * 2.4).rounded(.down)), pre = Int((sr * 0.018).rounded(.down))
    var chans: [[Float]] = []
    for c in 0..<2 {
      var d = [Float](repeating: 0, count: len)
      var seed = c == 1 ? 4242 : 1717, y = 0.0, e = 0.0
      func rnd() -> Double {
        seed = (seed * 16807) % 2147483647
        return (Double(seed) / 2147483647) * 2 - 1
      }
      for i in pre..<len {
        let t = Double(i - pre) / sr, a = 0.85 * M.exp(-t / 0.5) + 0.1
        y += a * (rnd() - y)
        d[i] = Float(y * M.exp(-t / 0.42) * M.min(1, t / 0.008))
      }
      for (ms, g) in [(23.0, 0.5), (31, 0.36), (47, 0.3), (59, 0.22), (73, 0.16)] {
        let i = Int(((sr * (ms + (c == 1 ? 3.1 : 0))) / 1000).rounded(.down))
        if i < len { d[i] = Float(Double(d[i]) + g * (c == 1 ? -1 : 1)) }
      }
      for i in 0..<len { e += Double(d[i]) * Double(d[i]) }
      let k = 1 / (e != 0 ? e : 1).squareRoot()
      for i in 0..<len { d[i] = Float(Double(d[i]) * k) }
      chans.append(d)
    }
    return Buffer(chans, sampleRate: sr)
  }

  // the quiet of a full house: a faint low air that never quite stops, breathing very slowly
  private func roomTone() {
    let src = BufferSource(hall), lp = Biquad(hall), hp = Biquad(hall), g = Gain(hall), lfo = Oscillator(hall), lg = Gain(hall)
    src.buffer = steady; src.loop = true
    lp.type = .lowpass; lp.frequency.value = 380; hp.type = .highpass; hp.frequency.value = 70
    g.gain.value = 0.0032; lfo.frequency.value = 0.06; lg.gain.value = 0.0012
    lfo.connect(lg); lg.connect(g.gain)
    src.connect(lp); lp.connect(hp); hp.connect(g); g.connect(master)
    src.start(); lfo.start()
  }

  // a quiet bed under each chapter: root and fifth, breathing slowly
  private func drone(_ key: [String]) {
    if droneKey == key && droneNodes != nil { return }
    droneKey = key
    let t = hall.currentTime
    if let old = droneNodes {
      old.g.gain.cancelScheduledValues(t); old.g.gain.setTargetAtTime(0.0001, t, 0.5)
      // ui.js stops them three seconds later by the clock; here by the hall's
      old.o1.stop(t + 3); old.o2.stop(t + 3); old.lfo.stop(t + 3)
    }
    let g = Gain(hall), f = Biquad(hall), o1 = Oscillator(hall), o2 = Oscillator(hall), lfo = Oscillator(hall), lg = Gain(hall)
    g.gain.setValueAtTime(0.0001, t); g.gain.setTargetAtTime(0.024, t, 1.4)
    f.type = .lowpass; f.frequency.value = 380
    o1.type = .sine; o1.frequency.value = Float(hz(key.count > 0 ? key[0] : ""))
    o2.type = .triangle; o2.frequency.value = Float(hz(key.count > 1 ? key[1] : "")); o2.detune.value = 5
    lfo.frequency.value = 0.07; lg.gain.value = 0.009
    lfo.connect(lg); lg.connect(g.gain)
    o1.connect(f); o2.connect(f); f.connect(g); g.connect(master)
    o1.start(t); o2.start(t); lfo.start(t)
    droneNodes = Drone(g: g, o1: o1, o2: o2, lfo: lfo)
  }

  // MARK: - strings

  private func ks(_ freq: Double) -> Buffer {
    // a string ui.js could not tune (no number, or none it can hold) is silent there
    guard freq.isFinite, freq > 1, freq < 1e6 else { return Buffer([[Float](repeating: 0, count: 2)], sampleRate: hall.sampleRate) }
    let key = Int(M.round(freq * 10))
    if let b = cache[key] { return b }
    let sr = hall.sampleRate, len = Int((sr * 1.9).rounded(.down)), N = Swift.max(2, Int(M.round(sr / freq)))
    var d = [Float](repeating: 0, count: len)
    var seed = key
    func rnd() -> Double {
      seed = (seed * 16807) % 2147483647
      return (Double(seed) / 2147483647) * 2 - 1
    }
    for i in 0..<Swift.min(N, len) { d[i] = Float(rnd()) }
    if N < len {
      for i in 1..<N { d[i] = Float(0.55 * Double(d[i]) + 0.45 * Double(d[i - 1])) }
      d[N] = Float(Double(d[0]) * 0.996)
      var i = N + 1
      while i < len {
        d[i] = Float(0.4982 * (Double(d[i - N]) + Double(d[i - N - 1])))
        i += 1
      }
    }
    let b = Buffer([d], sampleRate: sr)
    cache[key] = b
    return b
  }
  // the same pluck played backwards: a swell that ends in the attack, used when a string re-ties during rewind
  private func ksRev(_ freq: Double) -> Buffer {
    guard freq.isFinite, freq > 1, freq < 1e6 else { return Buffer([[Float](repeating: 0, count: 2)], sampleRate: hall.sampleRate) }
    let key = Int(M.round(freq * 10))
    if let b = rcache[key] { return b }
    let src = ks(freq).channels[0], sr = hall.sampleRate, n = Int((sr * 0.42).rounded(.down))
    var d = [Float](repeating: 0, count: n)
    for i in 0..<n { d[i] = Float(Double(src[n - 1 - i]) * M.min(1, Double(i) / (sr * 0.05))) }
    let b = Buffer([d], sampleRate: sr)
    rcache[key] = b
    return b
  }
  private func noteOf(_ len: Double) -> Double {
    Sound.SCALE[Int(M.round(clamp(1 - (len - 50) / 450, 0, 1) * Double(Sound.SCALE.count - 1)))]
  }

  // a sound goes to the stage (panned to where it happens) and, by wet, into the hall
  private func out(_ node: Node, _ x: Double?, _ wet: Double?) {
    if let x = x {
      let p = Panner(hall)
      p.pan.value = Float(clamp((x / W) * 1.6 - 0.8, -0.8, 0.8))
      node.connect(p); p.connect(master)
    } else {
      node.connect(master)
    }
    let w = wet ?? 0.25
    if let vi = verbIn, w > 0 { let s = Gain(hall, Float(w)); node.connect(s); s.connect(vi) }
  }

  // one tine of a music box: a bright struck tone with a faint metallic overtone that dies at once
  private func tine(_ f: Double, _ delay: Double, _ vol: Double, _ x: Double?) {
    let t = hall.currentTime + delay
    for (mul, v, dur) in [(1.0, 1.0, 1.6), (2.0, 0.2, 0.6), (5.4, 0.07, 0.1)] {
      let o = Oscillator(hall), g = Gain(hall)
      o.type = .sine; o.frequency.value = Float(f * mul)
      g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Float(vol * v), t + 0.004)
      g.gain.exponentialRampToValueAtTime(0.0001, t + dur)
      o.connect(g); out(g, x, 0.6); o.start(t); o.stop(t + dur + 0.05)
    }
  }
  private func tone(_ freq: Double, _ delay: Double, _ dur: Double, _ type: WaveType, _ vol: Double, _ glide: Double?,
                    _ x: Double?, _ wet: Double?) {
    let t = hall.currentTime + delay
    let o = Oscillator(hall), g = Gain(hall)
    o.type = type
    o.frequency.setValueAtTime(Float(freq), t)
    if truthy(glide) { o.frequency.exponentialRampToValueAtTime(Float(glide!), t + dur * 0.7) }
    g.gain.setValueAtTime(0.0001, t)
    g.gain.exponentialRampToValueAtTime(Float(vol), t + 0.012)
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur)
    o.connect(g); out(g, x, wet)
    o.start(t); o.stop(t + dur + 0.05)
  }
  /// a buffer of noise through a filter into a gain, as most of the sounds below begin
  private func noisy(_ buffer: Buffer, _ type: Biquad.Kind) -> (BufferSource, Biquad, Gain) {
    let src = BufferSource(hall), f = Biquad(hall), g = Gain(hall)
    src.buffer = buffer; f.type = type
    return (src, f, g)
  }

  // MARK: - the sounds

  private func pluck(_ len: Double, _ x: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ks(noteOf(len)); g.gain.value = 0.55
    src.connect(g); out(g, x, 0.3); src.start()
  }
  private func unpluck(_ len: Double, _ x: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ksRev(noteOf(len)); g.gain.value = 0.3
    src.connect(g); out(g, x, 0.2); src.start()
  }
  private func pluckHz(_ f: Double, _ x: Double?, _ vol: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ks(f); g.gain.value = Float(or(vol, 0.55))
    src.connect(g); out(g, x, 0.3); src.start()
  }
  private func unpluckHz(_ f: Double, _ x: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ksRev(f); g.gain.value = 0.3
    src.connect(g); out(g, x, 0.2); src.start()
  }
  private func chord(_ names: [String]) {
    for (i, n) in names.enumerated() { tone(hz(n), Double(i) * 0.09, 1.2, .triangle, 0.08, nil, nil, 0.4) }
  }
  private func arp(_ names: [String]) {
    for (i, n) in names.enumerated() { tone(hz(n), Double(i) * 0.08, 1.8, .sine, 0.1, nil, nil, 0.45) }
  }
  // a music box in the wings while the curtain is down: the act's own notes, high and small, slowing as it runs down
  private func musicBox(_ names: [String]) {
    let base = names.map(hz)
    guard base.count >= 4 else { return }
    var m = 1.0
    while base[0] * m < 700 { m *= 2 }
    let seq = [0, 1, 2, 3, 2, 1, 2, 3]
    var at = 0.1
    for (i, n) in seq.enumerated() {
      tine(base[n] * m, at, i == seq.count - 1 ? 0.05 : 0.065, W / 2 + (Double(n) - 1.5) * 30)
      at += 0.22 + Double(i * i) * 0.005 + (random() - 0.5) * 0.02
    }
  }
  // the lights come up: the clunk of a big switch somewhere backstage
  private func lights() {
    let t = hall.currentTime
    let (c, cf, cg) = noisy(noise, .bandpass)
    cf.frequency.value = 2600; cf.Q.value = 1.2
    cg.gain.setValueAtTime(0.06, t); cg.gain.exponentialRampToValueAtTime(0.0001, t + 0.012)
    c.connect(cf); cf.connect(cg); out(cg, W * 0.15, 0.5); c.start(t); c.stop(t + 0.03)
    let (n, nf, ng) = noisy(noise, .lowpass)
    nf.frequency.value = 190
    ng.gain.setValueAtTime(0.0001, t + 0.004); ng.gain.exponentialRampToValueAtTime(0.16, t + 0.012)
    ng.gain.exponentialRampToValueAtTime(0.0001, t + 0.17)
    n.connect(nf); nf.connect(ng); out(ng, W * 0.15, 0.4); n.start(t); n.stop(t + 0.2)
    tone(62, 0.004, 0.22, .sine, 0.08, 48, W * 0.15, 0.3)
  }
  private func rewind(_ dur: Double) {
    let t = hall.currentTime
    let (src, f, g) = noisy(noise, .bandpass)
    src.loop = true
    f.Q.value = 1.4
    f.frequency.setValueAtTime(260, t); f.frequency.exponentialRampToValueAtTime(2600, t + dur)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.13, t + dur * 0.35)
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur + 0.08)
    src.connect(f); f.connect(g); g.connect(master); src.start(t); src.stop(t + dur + 0.12)
    tone(98, 0, dur + 0.05, .sine, 0.07, 294, nil, 0)
  }
  private func chime(_ n: Double) {
    let k = clamp(n - 1, 0, 2)
    guard k == k.rounded(.down) else { return }  // ui.js would index the array with a fraction: no sound
    let f = [659.25, 783.99, 987.77][Int(k)]
    tone(f, 0, 1.3, .sine, 0.2, nil, nil, 0.45); tone(f * 2.005, 0, 0.5, .sine, 0.05, nil, nil, 0.45)
  }
  private func thud(_ v: Double, _ x: Double?) {
    let vol = clamp(v / 1500, 0.06, 0.5)
    let (src, f, g) = noisy(noise, .lowpass)
    f.frequency.value = 320
    let t = hall.currentTime
    g.gain.setValueAtTime(Float(vol), t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.16)
    src.connect(f); f.connect(g); out(g, x, 0.12); src.start(t); src.stop(t + 0.2)
    tone(92, 0, 0.14, .sine, vol * 0.7, 60, x, 0.12)
  }
  private func boing(_ x: Double?) {
    tone(150, 0, 0.42, .sine, 0.32, 360, x, 0.18); tone(300, 0.01, 0.2, .triangle, 0.05, 520, x, 0.18)
  }
  private func tink(_ x: Double?) {
    tone(1760, 0, 0.3, .triangle, 0.08, nil, x, 0.3); tone(2637, 0.012, 0.22, .sine, 0.05, nil, x, 0.3)
  }
  // glass breaking: a sharp crack, two bigger pieces that ring long and high, then a spill of small ones tinkling down
  private func shatter(_ x0: Double?) {
    let x = x0 ?? 0
    let t = hall.currentTime
    let (src, f, g) = noisy(noise, .highpass)
    f.frequency.value = 3000
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.26, t + 0.002)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.09)
    src.connect(f); f.connect(g); out(g, x0, 0.35); src.start(t); src.stop(t + 0.11)
    // a piece of glass rings clear, with an unharmonic overtone
    func ring(_ fr: Double, _ at: Double, _ vol: Double, _ dur: Double, _ px: Double) {
      tone(fr, at, dur, .sine, vol, nil, px, 0.45); tone(fr * 2.76, at, dur * 0.4, .sine, vol * 0.4, nil, px, 0.45)
    }
    ring(2300 + random() * 400, 0.003, 0.07, 0.42, x - 12)
    ring(3200 + random() * 500, 0.02, 0.05, 0.34, x + 14)
    var at = 0.05
    for k in 0..<12 {
      let fr = 3400 + random() * 3000, vol = 0.03 * (1 - Double(k) / 14), dur = 0.06 + random() * 0.09
      let px = x + (random() - 0.5) * 90
      ring(fr, at, vol, dur, px)
      at += 0.016 + random() * 0.028 * (1 + Double(k) * 0.3)
    }
  }
  // a glass puppet knocked hard, but not hard enough to break her: a clear ring, a warning
  private func clink(_ x: Double?, _ k0: Double) {
    let k = clamp(k0, 0.3, 1)
    tone(2489 + random() * 120, 0, 0.34, .sine, 0.07 * k, nil, x, 0.4)
    tone(6870, 0.004, 0.12, .sine, 0.028 * k, nil, x, 0.4)
  }
  // a gold string clicking into a mark
  private func tick(_ x: Double?) {
    tone(2200, 0, 0.035, .square, 0.025, nil, x, 0.08); tone(1100, 0, 0.05, .sine, 0.04, nil, x, 0.08)
  }
  private func save() { for (i, f) in [392, 493.88, 587.33].enumerated() { tone(f, Double(i) * 0.09, 1.2, .triangle, 0.08, nil, nil, 0.4) } }
  private func fail() { tone(233, 0, 0.7, .sine, 0.16, 110, nil, 0.35) }
  private func win() {
    for (i, f) in [293.66, 392, 493.88, 587.33].enumerated() { tone(f, Double(i) * 0.08, 1.8, .sine, 0.1, nil, nil, 0.45) }
  }
  private func snap(_ x: Double?, _ freq: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ks(or(freq, 987.77)); g.gain.value = 0.55; src.connect(g); out(g, x, nil); src.start()
    let (n, f, gn) = noisy(noise, .highpass)
    let t = hall.currentTime
    f.frequency.value = 1800
    gn.gain.setValueAtTime(0.25, t); gn.gain.exponentialRampToValueAtTime(0.0001, t + 0.09)
    n.connect(f); f.connect(gn); out(gn, x, nil); n.start(t); n.stop(t + 0.12)
  }
  // the curtain: a long soft rush of heavy cloth; when it closes, its hem settles on the boards
  private func curtain(_ open: Bool) {
    let t = hall.currentTime, d = open ? 1.3 : 0.95
    let (src, f, g) = noisy(steady, .bandpass)
    src.loop = true
    f.Q.value = 0.7
    f.frequency.setValueAtTime(open ? 360 : 950, t); f.frequency.exponentialRampToValueAtTime(open ? 1050 : 300, t + d)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.045, t + d * 0.45)
    g.gain.exponentialRampToValueAtTime(0.0001, t + d)
    src.connect(f); f.connect(g); out(g, W / 2, 0.45); src.start(t); src.stop(t + d + 0.05)
    if !open { tone(68, d - 0.06, 0.4, .sine, 0.05, 48, W / 2, 0.3) }
  }
  // his motif: two low notes a semitone apart, beating against each other under a soft growl
  private func motif(_ x: Double?, _ vol: Double?) {
    let t = hall.currentTime, f = Biquad(hall), g = Gain(hall), v = or(vol, 0.09)
    f.type = .lowpass; f.frequency.setValueAtTime(240, t); f.frequency.linearRampToValueAtTime(520, t + 0.9)
    f.frequency.linearRampToValueAtTime(200, t + 2.4)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Float(v), t + 0.55)
    g.gain.exponentialRampToValueAtTime(Float(v * 0.6), t + 1.5); g.gain.exponentialRampToValueAtTime(0.0001, t + 2.6)
    for (fr, ty, det) in [(73.42, WaveType.sawtooth, 0.0), (77.78, .sawtooth, -6), (36.71, .sine, 0)] {
      let o = Oscillator(hall); o.type = ty; o.frequency.value = Float(fr); o.detune.value = Float(det)
      o.connect(f); o.start(t); o.stop(t + 2.7)
    }
    f.connect(g); out(g, x, 0.5)
  }
  // a cannon: a deep thump and a burst of air
  private func boom(_ x: Double?) {
    let t = hall.currentTime
    let (src, f, g) = noisy(noise, .lowpass)
    f.frequency.setValueAtTime(1800, t); f.frequency.exponentialRampToValueAtTime(200, t + 0.35)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.5, t + 0.01)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.4)
    src.connect(f); f.connect(g); out(g, x, 0.3); src.start(t); src.stop(t + 0.45)
    tone(70, 0, 0.35, .sine, 0.4, 40, x, 0.3)
  }
  // the vaga is jerked from above: a short rush of air and a dull knock
  private func tug(_ x: Double?) {
    let t = hall.currentTime
    let (src, f, g) = noisy(noise, .bandpass)
    f.Q.value = 0.9
    f.frequency.setValueAtTime(380, t); f.frequency.exponentialRampToValueAtTime(1500, t + 0.12)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.16, t + 0.03)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.18)
    src.connect(f); f.connect(g); out(g, x, nil); src.start(t); src.stop(t + 0.2)
    tone(82, 0, 0.16, .sine, 0.12, 55, x, nil)
  }
  // a thread snaps taut somewhere above: a low pluck and his motif
  private func caught(_ x: Double?) {
    let src = BufferSource(hall), g = Gain(hall)
    src.buffer = ks(65.41); g.gain.value = 0.7; src.connect(g); out(g, x, 0.4); src.start()
    motif(x, 0.11)
  }
  // water: a splash is a short rush of noise falling in pitch, a low plop and a few bubbles
  private func splash(_ v: Double, _ x: Double?) {
    let t = hall.currentTime, vol = clamp(v / 1500, 0.05, 0.3)
    let (src, f, g) = noisy(noise, .bandpass)
    f.Q.value = 0.8
    f.frequency.setValueAtTime(2300, t); f.frequency.exponentialRampToValueAtTime(480, t + 0.3)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Float(vol), t + 0.012)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.34)
    src.connect(f); f.connect(g); out(g, x, 0.15); src.start(t); src.stop(t + 0.36)
    tone(140, 0, 0.2, .sine, vol * 0.8, 62, x, 0.15)
    for k in 0..<3 {
      let fr = 520 + random() * 480, at = 0.1 + Double(k) * 0.08 + random() * 0.05, gl = 1300 + random() * 700
      tone(fr, at, 0.07, .sine, vol * 0.22, gl, x, 0.15)
    }
  }
  // a valve running: a soft steady rush of water, lower while it drains
  private func pour(_ on: Bool, _ down: Bool) {
    if pourN == nil {
      if !on { return }
      let (src, f, g) = noisy(steady, .bandpass)
      src.loop = true; f.Q.value = 0.7; f.frequency.value = 1100; g.gain.value = 0.0001
      src.connect(f); f.connect(g); g.connect(master); src.start()
      pourN = Loop(src, f, g)
    }
    let p = pourN!
    if p.on == on && p.down == down { return }
    p.on = on; p.down = down
    let t = hall.currentTime
    p.g.gain.cancelScheduledValues(t); p.g.gain.setTargetAtTime(on ? 0.045 : 0.0001, t, on ? 0.08 : 0.18)
    p.f.frequency.setTargetAtTime(down ? 480 : 1150, t, 0.12)
  }
  // the wings: a rush of air past heavy cloth, carried from the side she went out at to the side she comes in at
  private func whoosh(_ x0: Double, _ x1: Double) {
    let t = hall.currentTime
    let (src, f, g) = noisy(steady, .bandpass)
    src.loop = true
    f.Q.value = 0.8
    f.frequency.setValueAtTime(420, t); f.frequency.exponentialRampToValueAtTime(1300, t + 0.12)
    f.frequency.exponentialRampToValueAtTime(380, t + 0.36)
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.12, t + 0.07)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.38)
    src.connect(f); f.connect(g)
    let p = Panner(hall)
    func pan(_ x: Double) -> Float { Float(clamp((x / W) * 1.6 - 0.8, -0.8, 0.8)) }
    p.pan.setValueAtTime(pan(x0), t); p.pan.linearRampToValueAtTime(pan(x1), t + 0.3)
    g.connect(p); p.connect(master)
    if let vi = verbIn { let s = Gain(hall, 0.3); g.connect(s); s.connect(vi) }
    src.start(t); src.stop(t + 0.42)
  }
  // a hoop lights: three bright tines going up, a little bell of the circus
  private func hoop(_ x: Double?) { tine(1318.5, 0, 0.07, x); tine(1975.5, 0.06, 0.05, x); tine(2637, 0.12, 0.03, x) }
  // two hands meet: a soft muffled clap (vol: quieter when they let go)
  private func clasp(_ x: Double?, _ vol: Double?) {
    let v = or(vol, 1), t = hall.currentTime
    let (src, f, g) = noisy(noise, .bandpass)
    f.frequency.value = 1100; f.Q.value = 0.9
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Float(0.2 * v), t + 0.004)
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.07)
    src.connect(f); f.connect(g); out(g, x, 0.3); src.start(t); src.stop(t + 0.09)
    tone(240, 0, 0.12, .sine, 0.07 * v, 190, x, 0.25)
  }
  // the plug of a sandbag pops out
  private func pop(_ x: Double?) { tone(900, 0, 0.06, .sine, 0.1, 1500, x, 0.2); tone(1800, 0.01, 0.03, .triangle, 0.03, nil, x, 0.2) }
  // sand running out of a bag: a fine hiss for as long as it runs
  private func trickle(_ on: Bool) {
    if trickleN == nil {
      if !on { return }
      let (src, f, g) = noisy(steady, .highpass)
      src.loop = true; f.frequency.value = 3800; g.gain.value = 0.0001
      src.connect(f); f.connect(g); out(g, W / 2, 0.15); src.start()
      trickleN = Loop(src, f, g)
    }
    let p = trickleN!
    if p.on == on { return }
    p.on = on
    let t = hall.currentTime
    p.g.gain.cancelScheduledValues(t); p.g.gain.setTargetAtTime(on ? 0.03 : 0.0001, t, on ? 0.05 : 0.12)
  }
  // wood or rope under a load; quiet and far off (vol, wet) it is the old house itself creaking somewhere in the dark
  private func creak(_ x: Double?, _ vol: Double?, _ wet: Double?) {
    let t = hall.currentTime, o = Oscillator(hall), f = Biquad(hall), g = Gain(hall)
    let loud = truthy(vol)
    let f0 = loud ? 55 + random() * 35 : 70
    let dur = loud ? 0.3 + random() * 0.35 : 0.32
    o.type = .sawtooth; o.frequency.setValueAtTime(Float(f0), t)
    o.frequency.linearRampToValueAtTime(Float(f0 * (1.6 + random() * 0.5)), t + dur * 0.9)
    f.type = .bandpass; f.frequency.value = Float(loud ? 700 + random() * 500 : 900); f.Q.value = 6
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(Float(or(vol, 0.09)), t + 0.05)
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur)
    o.connect(f); f.connect(g); out(g, x, wet ?? 0.35); o.start(t); o.stop(t + dur + 0.03)
  }
}
