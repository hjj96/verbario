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

/// an act of the programme: its name, the page of the puppeteer's diary that opens it, and the director's notes on its
/// page (what it brings that is new, and what stands out in it)
public struct Chapter { public let name: String, diary: String, nu: String, feat: String }
public let CHAPTERS: [Chapter] = [
  Chapter(name: "Threads", diary: "One fell through the door. An accident.",
          nu: "the cut; one swipe across two threads; order; the pendulum; the slide; a marionette on four threads",
          feat: "every level has a stage of its own: a switchback of slides, a wall with a narrow window; by the end two and three puppets, flying towards each other"),
  Chapter(name: "Hooks", diary: "They fall on their own. I’ll hang hooks — let them hang again.",
          nu: "a hook on a thread that catches a free puppet; the peg; a hook under a shelf; the trapeze — a bar on threads with a loop beneath; and the glass puppet, who breaks in a long fall",
          feat: "a hook brakes the flight and chooses the path; changes from hook to hook, a leap from pendulum to trapeze; a hook lets the glass puppet down gently; the first stages wider than the screen"),
  Chapter(name: "Trampolines", diary: "I’ll make the floor soft. Let them bounce back to me.",
          nu: "the trampoline; the golden string — pull it back and let go, and it throws the puppet across itself; a grey ledge on golden springs; the hoop, which shows the way and lights up when she flies through it",
          feat: "the deeper you pull, the farther the string throws: toss a puppet to a hook, onto a trampoline or onto another string; a throw on a tether; two puppets crossing in the air; a soft throw for the glass one; three strings in a row over the abyss"),
  Chapter(name: "Together", diary: "I’ll tie them together — let them drag each other down.",
          nu: "the battering sandbag; linked pairs; the double pendulum; the seesaw; buttons and gates; a floor that appears; two buttons at once; a grey cable with a lock",
          feat: "puppets and sandbags help each other: a sandbag sets a puppet swinging and opens the way, the seesaw launches, one puppet holds a wall open for another"),
  Chapter(name: "Elastic and Balloons", diary: "Elastic will bring any of them back.",
          nu: "the elastic: a lift on an elastic, the slingshot, the rubber hook, an elastic between two puppets; the balloon pulls upward, rolls along a sloping ceiling, presses a button from below; the bellows blow where their nozzle points; the wings — off one side of the stage and back in from the other",
          feat: "for the first time a puppet can fly higher than where she started, or drift down slowly under a balloon parachute; a wind switched on by a button; a hatch in the ceiling"),
  Chapter(name: "The Control Bar", diary: "I’ll work them myself.",
          nu: "carriages, wheels, moving platforms and doors, the lift, a button that starts a machine; the jolt — the control bar is yanked up and the puppet flies; the carriage in your hand — lead it by the white ring, with a puppet or a hook",
          feat: "the stage moves by itself: aim at a moving target and catch the rhythm; leaps from wheel to wheel and from wheel to string; a round dance of three puppets on one wheel"),
  Chapter(name: "Pulleys and Water", diary: "I’ll hang them on counterweights. I’ll pour in water. What is heavy sinks and does not let go.",
          nu: "a rope over a wheel, the counterweight sandbag, two puppets on one rope, two ropes at once; the rigging — a ledge on ropes you pull yourself by the white ring; the winch — turn the handle and it winds the thread; water and the tap — each quarter turn raises or lowers the water by one mark; and a sandbag with a hole, lighter as the sand runs out",
          feat: "solutions by weight: the heavier side does the lifting, and in water the puppet floats while the sandbag sinks; a door under water won’t open, and a puppet swims to a ledge at the waterline by herself; wind over water; the pulley paired with a rubber hook, a linked pair, a parachute and a window that closes"),
  Chapter(name: "Scissors", diary: "No hand can break a grey cable.",
          nu: "scissors on a button; grey cables, cut only by a machine; the greying thread — grey creeps down from the bar and the thread turns to cable",
          feat: "levels as machines: a sandbag, a friend or a balloon closes the scissors at the right moment; scissors together with an elastic, a counterweight and a second pair of scissors; a race against the grey — be quick before the thread turns to cable"),
  Chapter(name: "Darkness", diary: "I’ll put out the light. No one finds a door in the dark.",
          nu: "a stage in darkness; a hook in the dark sleeps and catches no one, and only light wakes it: a lamp that a button lights for a moment, a lantern on a thread or in her hand, a wandering beam, a spotlight on a carriage you lead",
          feat: "light becomes a tool: take it from a hook that must sleep, bring it to the one that must wake; the rest you read from memory and from the glint of the threads"),
  Chapter(name: "The Last Thread", diary: "I’ll come myself.",
          nu: "the puppeteer’s hand works the control bar and swings the puppets; a second hand with a hook; a hand that sleeps until a button wakes it; the puppeteer’s own thread, which lets everyone go at once",
          feat: "everything together, to the dance of the hand: hooks, seesaws, buttons and walls, a sandbag from the hand, the control bar in the dark; the last level — the puppeteer’s own thread"),
]
