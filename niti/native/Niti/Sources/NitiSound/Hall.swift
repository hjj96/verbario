// Hall.swift — the room the sounds of the play are heard in: a small Web Audio, as Chromium renders it (its
// third_party/blink/renderer/modules/webaudio and platform/audio): a graph of nodes pulled 128 frames at a time, each
// node mixing what is connected into it (mono heard on both sides, stereo as it is), the sounds' parameters following
// their timelines sample by sample. Sound.swift plays ui.js's sounds on it, node for node; the host only asks it for
// frames (render) and hands it the cues of the stage.
// Ported from Chromium: its BSD licences are in native/licenses/Chromium.txt.

import Foundation
#if canImport(os)
import os
#endif

/// the frames of one turn of the graph (Web Audio's render quantum)
public let QUANTUM = 128

/// one or two channels of a quantum
final class Bus {
  var channels: Int
  var ch: [[Float]]
  /// nothing sounds in it (its samples may be anything)
  var silent = true
  init(_ channels: Int) {
    self.channels = channels
    ch = [[Float](repeating: 0, count: QUANTUM), [Float](repeating: 0, count: QUANTUM)]
  }
  func zero() {
    for c in 0..<2 { for i in 0..<QUANTUM { ch[c][i] = 0 } }
    silent = true
  }
  /// adds `b` into it, mono to stereo as speakers do (the same on both sides), stereo to mono as their mean
  func add(_ b: Bus) {
    if b.silent { return }
    if silent {
      for c in 0..<2 { for i in 0..<QUANTUM { ch[c][i] = 0 } }
      silent = false
    }
    if channels == b.channels {
      for c in 0..<channels { ch[c].withUnsafeMutableBufferPointer { d in b.ch[c].withUnsafeBufferPointer { s in for i in 0..<QUANTUM { d[i] += s[i] } } } }
    } else if channels == 2 {
      for c in 0..<2 { ch[c].withUnsafeMutableBufferPointer { d in b.ch[0].withUnsafeBufferPointer { s in for i in 0..<QUANTUM { d[i] += s[i] } } } }
    } else {
      // as AudioBus::SumFromByDownMixing: two scaled adds (Vsma), not the mean taken at once
      ch[0].withUnsafeMutableBufferPointer { d in
        b.ch[0].withUnsafeBufferPointer { l in b.ch[1].withUnsafeBufferPointer { r in
          for i in 0..<QUANTUM { d[i] += 0.5 * l[i] }
          for i in 0..<QUANTUM { d[i] += 0.5 * r[i] }
        } }
      }
    }
  }
}

/// how a node's input takes its channels (Web Audio's channelCountMode, with a channelCount of two)
enum Mix { case max, clampedMax, explicit }

/// a node of the graph: what is connected into it is mixed, it makes its output once a quantum
class Node {
  unowned let hall: Hall
  var inputs: [Node] = []
  let out: Bus
  /// the quantum `out` holds
  var turn = -1
  /// it sounds no more: whatever it is connected to lets go of it
  var finished = false
  /// it lasts as long as the hall (the master, the hall's own sound)
  var keep = false
  let mix: Mix
  let input = Bus(1)

  init(_ hall: Hall, outputs: Int = 1, mix: Mix = .max) {
    self.hall = hall
    out = Bus(outputs)
    self.mix = mix
  }
  func connect(_ n: Node) { n.inputs.append(self) }
  func connect(_ p: Param) { p.inputs.append(self) }

  func pull(_ q: Int) -> Bus {
    if turn != q {
      turn = q
      process(q)
    }
    return out
  }
  /// fills `out` for quantum `q`
  func process(_ q: Int) {}

  /// the inputs, mixed into `input` (its channels by `mix`); an input that has finished sounds this last time and
  /// is let go
  @discardableResult func mixInputs(_ q: Int) -> Bus {
    var n = 0
    for i in inputs { n = Swift.max(n, i.pull(q).channels) }
    switch mix {
    case .max: input.channels = Swift.max(1, n)
    case .clampedMax: input.channels = Swift.min(2, Swift.max(1, n))
    case .explicit: input.channels = 2
    }
    input.silent = true
    var anyFinished = false
    for i in inputs {
      input.add(i.out)
      if i.finished { anyFinished = true }
    }
    if anyFinished { hall.letGo(&inputs) }
    return input
  }
  /// all it was fed has finished (asked before its inputs are pulled, so that the last quantum of what fed it is
  /// still heard: Chromium lets go of a finished source at the end of the quantum it finished in)
  var orphaned: Bool { inputs.isEmpty && !keep }
}

/// the hall: its clock, its graph, its output
public final class Hall {
  public let sampleRate: Double
  /// the first frame of the quantum to come
  public private(set) var frame = 0
  var quantum = 0
  /// the node whose output is heard (the compressor of Sound)
  var destination: Node? = nil
  /// the last quantum rendered, and how much of it has been taken
  private var outL = [Float](repeating: 0, count: QUANTUM), outR = [Float](repeating: 0, count: QUANTUM)
  private var spareAt = QUANTUM
  /// the wave tables of the oscillators, made once a hall
  private var waves: [WaveType: PeriodicWave] = [:]
  /// nodes let go of while rendering, kept so that they are freed outside the audio thread (see sweep)
  private var dead: [Node] = []
  private let lock = HallLock()

  public init(sampleRate: Double) {
    self.sampleRate = sampleRate
    dead.reserveCapacity(4096)
  }
  public var currentTime: Double { Double(frame) / sampleRate }

  /// runs `body` while the audio thread is kept out of the graph (to make, connect or change nodes)
  public func locked<T>(_ body: () throws -> T) rethrows -> T {
    lock.lock()
    defer { lock.unlock() }
    return try body()
  }

  /// the tables of a wave at this hall's rate (made on first asking: Sound asks for all four before it plays)
  func wave(_ type: WaveType) -> PeriodicWave {
    if let w = waves[type] { return w }
    let w = PeriodicWave(type, sampleRate: Float(sampleRate))
    waves[type] = w
    return w
  }

  /// removes the finished nodes from `nodes`, keeping them (while there is room) to be freed by `sweep`
  func letGo(_ nodes: inout [Node]) {
    for n in nodes where n.finished && dead.count < dead.capacity { dead.append(n) }
    nodes.removeAll { $0.finished }
  }
  /// takes the nodes let go of since the last sweep (call it under `locked`, and drop the result outside it)
  public func sweep() -> [AnyObject] {
    if dead.isEmpty { return [] }
    var d: [Node] = []
    d.reserveCapacity(4096)
    swap(&d, &dead)
    return d
  }

  /// renders one quantum into outL and outR
  private func renderQuantum() {
    var heard = false
    if let d = destination {
      let b = d.pull(quantum)
      if !b.silent {
        heard = true
        let r = b.channels == 2 ? 1 : 0
        for i in 0..<QUANTUM {
          outL[i] = b.ch[0][i]
          outR[i] = b.ch[r][i]
        }
      }
    }
    if !heard { for i in 0..<QUANTUM { outL[i] = 0; outR[i] = 0 } }
    frame += QUANTUM
    quantum += 1
  }

  /// `n` frames into `l` and `r` (whole quanta are rendered; what is over is kept for the next call)
  public func render(_ n: Int, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
    lock.lock()
    defer { lock.unlock() }
    var k = 0
    while k < n {
      if spareAt >= QUANTUM {
        renderQuantum()
        spareAt = 0
      }
      let m = Swift.min(n - k, QUANTUM - spareAt)
      for i in 0..<m {
        l[k + i] = outL[spareAt + i]
        r[k + i] = outR[spareAt + i]
      }
      k += m
      spareAt += m
    }
  }
  /// `seconds` of output as two arrays (for tests and tools)
  public func render(seconds: Double) -> (l: [Float], r: [Float]) {
    let n = Int((seconds * sampleRate).rounded())
    var l = [Float](repeating: 0, count: n), r = l
    l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in render(n, lp.baseAddress!, rp.baseAddress!) } }
    return (l, r)
  }
}

/// the lock between the thread that makes sounds and the audio thread (an unfair lock where there is one: it lends the
/// audio thread's priority to whoever holds it)
final class HallLock {
  #if canImport(os)
  private let p: UnsafeMutablePointer<os_unfair_lock>
  init() {
    p = .allocate(capacity: 1)
    p.initialize(to: os_unfair_lock())
  }
  deinit {
    p.deinitialize(count: 1)
    p.deallocate()
  }
  func lock() { os_unfair_lock_lock(p) }
  func unlock() { os_unfair_lock_unlock(p) }
  #else
  private let m = NSLock()
  func lock() { m.lock() }
  func unlock() { m.unlock() }
  #endif
}
