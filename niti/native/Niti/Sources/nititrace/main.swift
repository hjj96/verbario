// nititrace — the native engine's run of a level, step by step, as hashes of its whole state; the same lines as
// native/tools/jstrace.js writes from the web engine.
// usage: nititrace <level index> <sol|fail:K|idle|fuzz:S> [--plain] [--dump N] [--levels path]
//        nititrace all --ref DIR [--fuzz N]
//        nititrace all --digests FILE
//   all --ref: every level and every run (and N random players), compared line by line with the reference files in
//   DIR (<index>.<run>.<plain|cosm>.txt from `node native/tools/jstrace.js --all --out DIR --fuzz N`); prints the
//   first line where each run parts from it
//   all --digests: every run listed in FILE (from `jstrace.js --all --digests FILE`), compared by its digest
import Foundation
import NitiCore

var args = Array(CommandLine.arguments.dropFirst())
func opt(_ name: String) -> String? {
  guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
  let v = args[i + 1]
  args.removeSubrange(i...(i + 1))
  return v
}
let plain = args.contains("--plain")
args.removeAll { $0 == "--plain" }
let dumpAt = opt("--dump").flatMap { Int($0) }
let levels = try opt("--levels").map { try Levels.load($0) } ?? Levels.all
let refDir = opt("--ref")
let digestFile = opt("--digests")
let fuzzRuns = opt("--fuzz").flatMap { Int($0) } ?? 0
let which = args.first ?? "0"
let runArg = args.count > 1 ? args[1] : "sol"
let start = Date()
func took() -> String { String(format: "%.1f s", Date().timeIntervalSince(start)) }

if which == "all", let file = digestFile {
  // every run the digest file lists: the same digest, or say which run parts
  let text = try String(contentsOfFile: file, encoding: .utf8)
  var bad = 0, total = 0
  for line in text.split(separator: "\n") {
    let f = line.split(separator: " ", maxSplits: 4).map(String.init)
    guard f.count >= 4, let i = Int(f[0]), i < levels.count, let run = TraceRun(f[1]) else { print("bad line:", line); bad += 1; continue }
    total += 1
    let lines = traceLevel(levels[i], run, cosmetic: f[2] == "cosm")
    if traceDigest(lines) != f[3] {
      bad += 1
      print(i, f[1], f[2], levels[i]["id"].str ?? "?", "differs; web:", f.count > 4 ? f[4] : "-", "native:", lines.last ?? "-")
    }
  }
  print("\(total) runs, \(bad) differ, \(took())")
  exit(bad == 0 ? 0 : 1)
}

if which == "all" {
  // every level, every run: compare with the reference files and say where they part
  var bad = 0, total = 0
  for (i, lv) in levels.enumerated() {
    var runs = ["sol", "idle"]
    for k in 0..<(lv["fails"].arr?.count ?? 0) { runs.append("fail:\(k)") }
    for k in 0..<fuzzRuns { runs.append("fuzz:\(k)") }
    for r in runs {
      for cosm in [true, false] {
        total += 1
        let lines = traceLevel(lv, TraceRun(r)!, cosmetic: cosm)
        let tag = "\(i).\(r.replacingOccurrences(of: ":", with: "")).\(cosm ? "cosm" : "plain")"
        guard let dir = refDir, let ref = try? String(contentsOfFile: dir + "/" + tag + ".txt", encoding: .utf8) else {
          print(tag, "no reference"); bad += 1; continue
        }
        let rl = ref.split(separator: "\n").map(String.init)
        var first: Int? = nil
        for k in 0..<max(rl.count, lines.count) where k >= rl.count || k >= lines.count || rl[k] != lines[k] { first = k; break }
        if let f = first {
          bad += 1
          print(tag, lv["id"].str ?? "?", "parts at line", f, "js:", f < rl.count ? rl[f] : "-", "swift:", f < lines.count ? lines[f] : "-")
        }
      }
    }
  }
  print("\(total) runs, \(bad) differ, \(took())")
  exit(bad == 0 ? 0 : 1)
}

guard let run = TraceRun(runArg), let i = Int(which), i >= 0, i < levels.count else {
  print("usage: nititrace <level index> <sol|fail:K|idle|fuzz:S> [--plain] [--dump N] | all --ref DIR [--fuzz N] | all --digests FILE")
  exit(2)
}
for line in traceLevel(levels[i], run, cosmetic: !plain, dumpAt: dumpAt) { print(line) }
