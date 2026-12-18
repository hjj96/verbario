// Music.swift — the notes of the stage (ui.js: hz, KEYS, keyOf, stringHz, harpHz) and the acts of the programme.
// The sound itself is the host's: the stage says what sounds, with these numbers, through Stage.onSound.

import Foundation
import NitiCore

let SEMI: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
/// a note's name ('G4', 'C#5', 'Bb3') as a frequency
public func hz(_ name: String) -> Double {
  let c = Array(name)
  guard c.count == 2 || c.count == 3, let semi = SEMI[c[0]], let oct = c.last?.wholeNumberValue else { return 440 }
  var acc = 0
  if c.count == 3 { if c[1] == "#" { acc = 1 } else if c[1] == "b" { acc = -1 } else { return 440 } }
  let midi = (oct + 1) * 12 + semi + acc
  return 440 * pow(2, Double(midi - 69) / 12)
}

public struct Key {
  public let scale: [String], triad: [String], arp: [String], drone: [String]
}
let KEYS: [Int: Key] = [
  1: Key(scale: ["G3", "A3", "B3", "D4", "E4", "G4", "A4", "B4", "D5", "E5", "G5"], triad: ["G4", "B4", "D5"], arp: ["G4", "B4", "D5", "G5"], drone: ["G2", "D3"]),
  2: Key(scale: ["E3", "G3", "A3", "B3", "D4", "E4", "G4", "A4", "B4", "D5", "E5"], triad: ["E4", "G4", "B4"], arp: ["E4", "G4", "B4", "E5"], drone: ["E2", "B2"]),
  3: Key(scale: ["A3", "B3", "C#4", "E4", "F#4", "A4", "B4", "C#5", "E5", "F#5", "A5"], triad: ["A4", "C#5", "E5"], arp: ["A4", "C#5", "E5", "A5"], drone: ["A2", "E3"]),
  4: Key(scale: ["D3", "E3", "F#3", "A3", "B3", "D4", "E4", "F#4", "A4", "B4", "D5"], triad: ["D4", "F#4", "A4"], arp: ["D4", "F#4", "A4", "D5"], drone: ["D2", "A2"]),
  5: Key(scale: ["B2", "D3", "E3", "F#3", "A3", "B3", "D4", "E4", "F#4", "A4", "B4"], triad: ["B3", "D4", "F#4"], arp: ["B3", "D4", "F#4", "B4"], drone: ["B1", "F#2"]),
  6: Key(scale: ["C3", "D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4", "A4", "C5"], triad: ["C4", "E4", "G4"], arp: ["C4", "E4", "G4", "C5"], drone: ["C2", "G2"]),
  7: Key(scale: ["F#3", "A3", "B3", "C#4", "E4", "F#4", "A4", "B4", "C#5", "E5", "F#5"], triad: ["F#4", "A4", "C#5"], arp: ["F#4", "A4", "C#5", "F#5"], drone: ["F#2", "C#3"]),
]
/// the key of a level's chapter (the chapters after the seventh keep the first)
public func keyOf(_ lv: J) -> Key { KEYS[lv["ch"].int ?? 1] ?? KEYS[1]! }

/// the note of a string: the level may name it; else a short string sings higher
func stringHz(_ lv: J, _ s: Str) -> Double {
  let k = s.hook >= 0 ? "h\(s.hook)" : String(s.id)
  if let n = lv["notes"][k].str { return hz(n) }
  let sc = keyOf(lv).scale
  return hz(sc[Int(M.round(clamp(1 - (s.len - 50) / 450, 0, 1) * Double(sc.count - 1)))])
}
func harpHz(_ lv: J, _ h: Harp) -> Double {
  let sc = keyOf(lv).scale
  return hz(sc[Int(M.round(clamp(1 - (h.L - 60) / 160, 0, 1) * Double(sc.count - 1)))])
}

/// what sounds, said by the stage: the name of a sound of ui.js's Sound and its arguments (nil where ui.js passes null)
public struct Cue: CustomStringConvertible {
  public let name: String
  public let args: [Double?]
  public let notes: [String]
  init(_ name: String, _ args: [Double?] = [], notes: [String] = []) { self.name = name; self.args = args; self.notes = notes }
  public var description: String { name + "(" + args.map { $0.map { String($0) } ?? "null" }.joined(separator: ", ") + (notes.isEmpty ? "" : " " + notes.joined(separator: " ")) + ")" }
}

/// an act of the programme: its name, and the page of the puppeteer's diary that opens it
public struct Chapter { public let name: String, diary: String }
public let CHAPTERS: [Chapter] = [
  Chapter(name: "Threads", diary: "One fell through the door. An accident."),
  Chapter(name: "Hooks", diary: "They fall on their own. I’ll hang hooks — let them hang again."),
  Chapter(name: "Trampolines", diary: "I’ll make the floor soft. Let them bounce back to me."),
  Chapter(name: "Together", diary: "I’ll tie them together — let them drag each other down."),
  Chapter(name: "Elastic and Balloons", diary: "Elastic will bring any of them back."),
  Chapter(name: "The Control Bar", diary: "I’ll work them myself."),
  Chapter(name: "Pulleys and Water", diary: "I’ll hang them on counterweights. I’ll pour in water. What is heavy sinks and does not let go."),
  Chapter(name: "Scissors", diary: "No hand can break a grey cable."),
  Chapter(name: "Darkness", diary: "I’ll put out the light. No one finds a door in the dark."),
  Chapter(name: "The Last Thread", diary: "I’ll come myself."),
]
