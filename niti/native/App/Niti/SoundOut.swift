// SoundOut.swift — the play's sounds on the phone: the hall of NitiSound (the Web Audio of ui.js, rendered as Chromium
// renders it) played by AVAudioEngine through a source node, whose render block asks the hall for each buffer of
// frames. The session is ambient, as a web page's sound is: it mixes with whatever else plays, and the silent switch
// silences it. The hall runs at the rate of the hardware when the app starts; if the route changes it later, the
// engine's mixer converts. In the background the engine is paused (ui.js suspends its context when the page is
// hidden): the hall's time stops with it, and goes on where it stopped. Where there is no output (a simulator on a
// machine without one), the hall is kept and played into, and nothing is heard.

import AVFoundation
import NitiCore
import NitiSound
import NitiStage

final class SoundOut {
  let sound: Sound
  private let engine = AVAudioEngine()
  /// the output has a device (channels and a rate)
  private let heard: Bool
  /// the app is in front: the engine should run
  private var awake = true
  private var observers: [NSObjectProtocol] = []

  init(muted: Bool) {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, mode: .default, options: [])
    try? session.setActive(true)
    let out = engine.outputNode.outputFormat(forBus: 0)
    heard = out.sampleRate >= 8000 && out.channelCount > 0
    let rate = heard ? out.sampleRate : 48000
    let sound = Sound(sampleRate: rate, muted: muted)
    self.sound = sound
    guard heard, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
    let hall = sound.hall
    let node = AVAudioSourceNode(format: format) { silence, _, frames, data -> OSStatus in
      let list = UnsafeMutableAudioBufferListPointer(data)
      guard list.count >= 2, let l = list[0].mData?.assumingMemoryBound(to: Float.self),
            let r = list[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
      hall.render(Int(frames), l, r)
      silence.pointee = false
      return noErr
    }
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    engine.prepare()
    let nc = NotificationCenter.default
    // a call or an alarm stops the engine; it starts again when they are over
    observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] n in
      guard let self = self, let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
      self.run()
    })
    // a new route (headphones, another rate) stops it too
    observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
      self?.run()
    })
    run()
  }

  deinit {
    for o in observers { NotificationCenter.default.removeObserver(o) }
    if heard { engine.stop() }
  }

  /// what the stage says (Stage.onSound)
  func play(_ cue: Cue) { sound.play(cue.name, cue.args, notes: cue.notes) }
  /// the programme's thread of an act is snipped (ui.js: Sound.pluckHz(hz(KEYS[ci + 1].arp[3]), W·0.62 or 0.38, 0.3))
  func snip(_ ci: Int, _ hz: Double) { sound.play("pluckHz", [hz, W * (ci % 2 == 1 ? 0.62 : 0.38), 0.3]) }
  func setMuted(_ on: Bool) { sound.setMuted(on) }

  /// the app goes to the background (sleep) or comes back (ui.js Sound.sleep and Sound.wake)
  func setAwake(_ on: Bool) {
    awake = on
    if on { run() } else if heard && engine.isRunning { engine.pause() }
  }

  private func run() {
    guard heard, awake, !engine.isRunning else { return }
    try? AVAudioSession.sharedInstance().setActive(true)
    do { try engine.start() } catch { /* no output now (the simulator without a device, a call): the next wake tries again */ }
  }
}
