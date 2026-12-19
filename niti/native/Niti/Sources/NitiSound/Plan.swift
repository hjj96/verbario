// Plan.swift — a plan of cues, played as native/tools/soundshot.js plays it into Chromium: the hall made with the plan's
// dice (mulberry32 from its seed, as Math.random is there), each cue played at its frame (a whole quantum: where an
// offline context can stop), the frames rendered as the left channel then the right. nitiaudio and the tests play
// plans; the game plays its cues live.

import Foundation
import NitiCore

public struct SoundPlan {
  public struct Cue {
    public var frame: Int
    public var name: String
    /// a cue's numbers; nil where the plan has null (as ui.js has undefined or null)
    public var args: [Double?]
    public var notes: [String]
    public init(frame: Int, name: String, args: [Double?] = [], notes: [String] = []) {
      self.frame = frame; self.name = name; self.args = args; self.notes = notes
    }
  }
  public var rate: Double
  public var frames: Int
  public var seed: UInt32
  public var muted: Bool
  /// the hall without its echo (as ui.js plays on when a convolver cannot be made)
  public var dry: Bool
  public var cues: [Cue]

  public init(rate: Double, frames: Int, seed: UInt32 = 1, muted: Bool = false, dry: Bool = false, cues: [Cue]) {
    self.rate = rate; self.frames = frames; self.seed = seed; self.muted = muted; self.dry = dry; self.cues = cues
  }

  /// { "rate": 48000, "frames": 144000, "seed": 7, "muted": false, "dry": false,
  ///   "cues": [ { "frame": 1408, "name": "pluck", "args": [200, 120], "notes": [] }, ... ] }
  public init?(json: Any) {
    guard let p = json as? [String: Any], let rate = (p["rate"] as? NSNumber)?.doubleValue,
          let frames = (p["frames"] as? NSNumber)?.intValue else { return nil }
    var cues: [Cue] = []
    for case let c as [String: Any] in p["cues"] as? [Any] ?? [] {
      guard let frame = (c["frame"] as? NSNumber)?.intValue, let name = c["name"] as? String else { return nil }
      cues.append(Cue(frame: frame, name: name, args: (c["args"] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue },
                      notes: c["notes"] as? [String] ?? []))
    }
    self.init(rate: rate, frames: frames, seed: UInt32(truncatingIfNeeded: (p["seed"] as? NSNumber)?.intValue ?? 1),
              muted: p["muted"] as? Bool ?? false, dry: p["dry"] as? Bool ?? false, cues: cues)
  }

  /// the frames, the left channel then the right
  public func render() -> [Float] {
    var dice = Dice(seed)
    let sound = Sound(sampleRate: rate, muted: muted, echo: !dry, random: { dice.next() })
    var out = [Float](repeating: 0, count: frames * 2)
    var at = 0
    func renderTo(_ f: Int) {
      let n = Swift.min(f, frames) - at
      if n <= 0 { return }
      out.withUnsafeMutableBufferPointer { p in sound.hall.render(n, p.baseAddress! + at, p.baseAddress! + frames + at) }
      at += n
    }
    // in time order, and as listed within a frame (as the context plays them)
    for (_, c) in cues.enumerated().sorted(by: { ($0.1.frame, $0.0) < ($1.1.frame, $1.0) }) {
      renderTo(c.frame)
      sound.play(c.name, c.args, notes: c.notes)
    }
    renderTo(frames)
    return out
  }
}
