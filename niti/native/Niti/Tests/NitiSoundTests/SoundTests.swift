// SoundTests.swift — NitiSound held to Chromium's Web Audio, sound by sound. Resources/web-sounds.json
// (native/tools/soundprints.js) has a plan for each sound of ui.js and prints of Chromium's render of it: its energy
// block by block and three short stretches of its samples. Each plan is rendered here and set against them.
// Chromium is not the same to the last bit from run to run (about -146 dB), nor is NitiSound Chromium's equal to the
// last bit (the tables of its waves and the echo of the hall come from an FFT of its own: about -122 dB at worst), so
// the envelope must be within -100 dB of Chromium's and the stretches within -90 dB; whether the frames are the same
// to the last bit as on Linux, where the prints were made, is said, not asked for.

import Foundation
import XCTest
import NitiSound

final class SoundTests: XCTestCase {
  private struct Missing: Error {}

  private func prints() throws -> [String: Any] {
    guard let url = Bundle.module.url(forResource: "web-sounds", withExtension: "json", subdirectory: "Resources")
            ?? Bundle.module.url(forResource: "web-sounds", withExtension: "json") else { throw Missing() }
    guard let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] else { throw Missing() }
    return root
  }

  /// base64 of float32, little-endian
  private func floats(_ any: Any?) -> [Float] {
    guard let s = any as? String, let d = Data(base64Encoded: s) else { return [] }
    return d.withUnsafeBytes { raw in
      (0..<(raw.count / 4)).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
    }
  }

  /// FNV-1a, 64 bits, over the bytes of the frames (as soundprints.js has it)
  private func fnv(_ x: [Float]) -> String {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    x.withUnsafeBytes { for b in $0 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 } }
    let s = String(h, radix: 16)
    return String(repeating: "0", count: 16 - s.count) + s
  }

  func testSoundsAsChromiumRendersThem() throws {
    let root = try prints()
    let block = (root["block"] as? NSNumber)?.intValue ?? 1024, window = (root["window"] as? NSNumber)?.intValue ?? 128
    let sounds = root["sounds"] as? [Any] ?? []
    XCTAssertGreaterThanOrEqual(sounds.count, 34, "a print for each sound of ui.js")
    var worstEnvelope = -Double.infinity, worstStretch = Double.infinity, envelopeName = "", stretchName = ""
    var same = 0, hashed = 0
    for case let s as [String: Any] in sounds {
      let name = s["name"] as? String ?? "?"
      guard let planJSON = s["plan"], let plan = SoundPlan(json: planJSON) else { XCTFail("\(name): no plan"); continue }
      let x = plan.render(), frames = plan.frames
      XCTAssertEqual(x.count, 2 * frames)

      // the envelope: the energy of each block of each channel
      let e = floats(s["energy"]), nb = (frames + block - 1) / block
      XCTAssertEqual(e.count, 2 * nb, "\(name): energy blocks")
      var ep = 0.0, ed = 0.0
      if e.count == 2 * nb {
        for c in 0..<2 {
          for j in 0..<nb {
            var sum = 0.0
            for i in (j * block)..<Swift.min(frames, (j + 1) * block) { let v = Double(x[c * frames + i]); sum += v * v }
            let w = Double(e[c * nb + j])
            ep += w
            ed += (w.squareRoot() - sum.squareRoot()) * (w.squareRoot() - sum.squareRoot())
          }
        }
      }
      let envelope = ed > 0 ? 10 * log10(ed / ep) : -Double.infinity
      XCTAssertLessThan(envelope, -100, "\(name): the envelope is \(envelope) dB off Chromium's")
      if envelope > worstEnvelope { worstEnvelope = envelope; envelopeName = name }

      // the stretches: the samples themselves
      let at = (s["at"] as? [NSNumber] ?? []).map { $0.intValue }, w = floats(s["samples"])
      XCTAssertEqual(w.count, at.count * 2 * window, "\(name): stretches")
      var wp = 0.0, wd = 0.0
      if w.count == at.count * 2 * window {
        for (k, a) in at.enumerated() {
          for c in 0..<2 {
            for i in 0..<window {
              let r = Double(w[(2 * k + c) * window + i]), v = Double(x[c * frames + a + i])
              wp += r * r
              wd += (r - v) * (r - v)
            }
          }
        }
      }
      let stretch = wd > 0 ? 10 * log10(wp / wd) : Double.infinity
      XCTAssertGreaterThan(stretch, 90, "\(name): the samples are \(stretch) dB from Chromium's")
      if stretch < worstStretch { worstStretch = stretch; stretchName = name }

      if let linux = s["linux"] as? String {
        hashed += 1
        if fnv(x) == linux { same += 1 } else { print("sound: \(name) is not the same to the last bit as on Linux") }
      }
    }
    let f = { (v: Double) in String(format: "%.1f", v) }
    print("sound: \(sounds.count) sounds against Chromium \(root["chromium"] as? String ?? "?"): envelope \(f(worstEnvelope)) dB "
          + "at worst (\(envelopeName)), samples \(f(worstStretch)) dB at worst (\(stretchName)); "
          + "the same to the last bit as on Linux: \(same) of \(hashed)")
  }

  func testAPlanReadsAsSoundshotWritesIt() throws {
    let json = try JSONSerialization.jsonObject(with: Data("""
      {"rate": 48000, "frames": 1280, "seed": 7, "cues": [
        {"frame": 256, "name": "snap", "args": [200, null], "notes": []},
        {"frame": 0, "name": "drone", "args": [], "notes": ["G2", "D3"]}]}
      """.utf8))
    let plan = try XCTUnwrap(SoundPlan(json: json))
    XCTAssertEqual(plan.rate, 48000)
    XCTAssertEqual(plan.frames, 1280)
    XCTAssertEqual(plan.cues.count, 2)
    XCTAssertEqual(plan.cues[0].args.count, 2)
    XCTAssertNil(plan.cues[0].args[1])
    XCTAssertEqual(plan.cues[1].notes, ["G2", "D3"])
    XCTAssertFalse(plan.muted)
    let x = plan.render()
    XCTAssertEqual(x.count, 2560)
    XCTAssertTrue(x.allSatisfy { $0.isFinite })
    XCTAssertTrue(x.contains { $0 != 0 }, "the drone is heard from the first frame")
  }

  func testMutedIsSilent() {
    let plan = SoundPlan(rate: 48000, frames: 4096, muted: true, cues: [.init(frame: 0, name: "boom", args: [200])])
    XCTAssertTrue(plan.render().allSatisfy { $0 == 0 })
  }
}
