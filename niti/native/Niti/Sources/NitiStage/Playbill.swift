// Playbill.swift — what ui.js keeps and says around the stage: the progress it keeps in localStorage (niti.best,
// niti.pages, niti.lessons, niti.seen, niti.last, niti.muted, niti.ghost, niti.notes), the counts of an act (actInfo)
// and of the puppets set free (freeCount), and the words of a won scene (showResult). The host keeps the values where
// it likes (KeyValues), as the same JSON text, and shows the words as it likes.

import Foundation
import NitiCore

/// where the progress is kept: each value as JSON text, under the name ui.js gives it (without "niti.")
public protocol KeyValues: AnyObject {
  func get(_ key: String) -> String?
  func set(_ key: String, _ json: String)
}

/// progress kept in memory only (for tests and comparisons)
public final class MemoryKeyValues: KeyValues {
  public var all: [String: String] = [:]
  public init() {}
  public func get(_ key: String) -> String? { all[key] }
  public func set(_ key: String, _ json: String) { all[key] = json }
}

/// the progress of the play (ui.js best, pages, lessons, seen and the settings), read once and written as it changes
public final class Saved {
  let kv: KeyValues
  /// the most sparks taken on each level won (by its id): a level is won when it has a best
  public private(set) var best: [String: Int]
  /// the acts whose page of the diary has been shown (from 1)
  public private(set) var pages: Set<Int>
  /// the gestures made at least once
  public private(set) var lessons: Set<String>
  /// the levels won whose door in the programme has been seen lit
  public private(set) var seen: Set<String>
  /// the last level played
  public var last: Int { didSet { if last != oldValue { kv.set("last", String(last)) } } }
  public var muted: Bool { didSet { kv.set("muted", muted ? "true" : "false") } }
  /// the ghost of the last try is shown
  public var ghost: Bool { didSet { kv.set("ghost", ghost ? "true" : "false") } }
  /// the notes of the levels are shown on an act's page
  public var notes: Bool { didSet { kv.set("notes", notes ? "true" : "false") } }

  public init(_ kv: KeyValues) {
    self.kv = kv
    func obj(_ k: String) -> [String: Any] {
      guard let s = kv.get(k), let d = s.data(using: .utf8),
            let o = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) as? [String: Any] else { return [:] }
      return o
    }
    func flag(_ k: String, _ d: Bool) -> Bool {
      guard let s = kv.get(k) else { return d }
      return s == "true" ? true : s == "false" ? false : d
    }
    var b: [String: Int] = [:]
    for (k, v) in obj("best") { if let n = v as? NSNumber { b[k] = n.intValue } }
    best = b
    pages = Set(obj("pages").compactMap { k, v in (v as? Bool) == true ? Int(k) : nil })
    lessons = Set(obj("lessons").compactMap { k, v in (v as? Bool) == true ? k : nil })
    seen = Set(obj("seen").compactMap { k, v in (v as? Bool) == true ? k : nil })
    last = kv.get("last").flatMap { Int($0) } ?? 0
    muted = flag("muted", false)
    ghost = flag("ghost", true)
    notes = flag("notes", false)
  }

  func write(_ k: String, _ o: [String: Any]) {
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]), let s = String(data: d, encoding: .utf8) else { return }
    kv.set(k, s)
  }
  func writeSet<T: Hashable>(_ k: String, _ s: Set<T>, _ key: (T) -> String) {
    var o: [String: Any] = [:]
    for v in s { o[key(v)] = true }
    write(k, o)
  }
  /// a level is won with this many sparks: its best is kept (ui.js: best[id] = got when better)
  public func won(_ id: String, _ got: Int) {
    if let prev = best[id], got <= prev { return }
    best[id] = got
    write("best", best)
  }
  public func page(_ ch: Int) {
    if pages.insert(ch).inserted { writeSet("pages", pages) { String($0) } }
  }
  public func learned(_ kind: String) {
    if lessons.insert(kind).inserted { writeSet("lessons", lessons) { $0 } }
  }
  public func saw(_ ids: [String]) {
    var changed = false
    for id in ids where seen.insert(id).inserted { changed = true }
    if changed { writeSet("seen", seen) { $0 } }
  }
  /// the programme's reset: what was won, seen, shown and learned is forgotten (the settings stay)
  public func reset() {
    best = [:]; seen = []; pages = []; lessons = []
    write("best", [:]); write("seen", [:]); write("pages", [:]); write("lessons", [:])
  }
}

/// an act in the programme (ui.js actInfo): its levels (by their index), how many are won, how many of those were seen
/// lit, and whether the level on the stage is one of them
public struct ActInfo: Equatable {
  public let mine: [Int]
  public let done: Int
  public let shown: Int
  public let cur: Bool
  public var n: Int { mine.count }
}

/// the words of a won scene (showResult)
public struct ResultWords: Equatable {
  public var title = "Free"
  public var got = 0, of = 0
  public var meta = ""
  public var freed = ""
  /// the line above the diary's words (nil: none)
  public var diaryPage: String? = nil
  /// a line of the diary under the result (nil: none)
  public var diary: String? = nil
  /// the primary button: "Next", or "Levels" after the last level
  public var next = "Next"
}

/// numbers in words, as a book would say them
let NUM = ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
func plural(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? one : many }
func said(_ n: Int) -> String { n <= 10 && n >= 0 ? NUM[n] : String(n) }
public func cutsWords(_ n: Int) -> String { n <= 0 ? "no cuts" : said(n) + " " + plural(n, "cut", "cuts") }
public func sparksWords(_ got: Int, _ of: Int) -> String {
  if got >= of { return of == 1 ? "the spark" : "all sparks" }
  if got <= 0 { return "no sparks" }
  return said(got) + " " + plural(got, "spark", "sparks") + " of " + said(of)
}

extension Stage {
  /// an act of the programme by its index (0 for Act One)
  public func actInfo(_ ci: Int, _ p: Saved) -> ActInfo {
    var mine: [Int] = []
    for (li, lv) in levels.enumerated() where (lv["ch"].int ?? 1) == ci + 1 { mine.append(li) }
    let won = mine.filter { p.best[levels[$0]["id"].str ?? ""] != nil }
    return ActInfo(mine: mine, done: won.count, shown: won.filter { p.seen.contains(levels[$0]["id"].str ?? "") }.count,
                   cur: mine.contains(idx))
  }
  /// the puppets set free, of all there are in the play
  public func freeCount(_ p: Saved) -> (free: Int, total: Int) {
    var free = 0, total = 0
    for lv in levels {
      let n = lv["puppets"].items.count
      total += n
      if p.best[lv["id"].str ?? ""] != nil { free += n }
    }
    return (free, total)
  }
  /// the scene is won (StageUI.result): its words, as showResult writes them; the progress keeps the scene's best.
  /// Call it once for each win
  public func resultWords(_ p: Saved) -> ResultWords {
    var r = ResultWords()
    let got = world.sparks.filter { $0.taken }.count, of = world.sparks.count
    let id = level["id"].str ?? "", ci = (level["ch"].int ?? 1) - 1
    let wasDone = actInfo(ci, p).done
    p.won(id, got)
    r.got = got; r.of = of
    let meta = sparksWords(got, of) + " · " + cutsWords(world.cuts)
    r.meta = meta.prefix(1).uppercased() + meta.dropFirst()
    r.next = idx == levels.count - 1 ? "Levels" : "Next"
    // how many are free in all, and the act's thread when this win is the last of its act
    let fc = freeCount(p), ai = actInfo(ci, p)
    r.freed = "\(fc.free) of \(fc.total) set free"
      + (ai.n > 0 && ai.done == ai.n && wasDone < ai.n && ci >= 0 && ci < ACT_WORDS.count ? " · Act " + ACT_WORDS[ci] + "’s thread is cut" : "")
    if idx == 0 {
      // the first escape: someone noticed
      r.diaryPage = "From the puppeteer’s diary · I"
      r.diary = CHAPTERS[0].diary
    }
    if idx == levels.count - 1 && id == "hd20" {
      // the very last level: the puppeteer's own thread is cut
      r.title = "All Free"
      r.meta = "The last thread is cut"
      r.freed = "Thank you for playing · " + (fc.free >= fc.total ? "all \(fc.total)" : "\(fc.free) of \(fc.total)") + " set free"
      r.diaryPage = nil
      r.diary = "But someone holds the puppeteer’s strings, too."
    }
    return r
  }
}
