// nitishot — the stage drawn here, with Cairo, to be held to the web build's frames.
// usage: nitishot card OPS.json OUT.png [W H DPR]   a test card: canvas operations from a JSON list (tools/cardshot.js
//                                                   draws the same list in a browser)
//        nitishot diff A.png B.png OUT.png          how far two frames are apart: numbers, and A | B | difference
//        nitishot frames PLAN.json OUTDIR [WEBDIR]  the stage plays a plan of tools/frameshot.js and its shots are
//                                                   saved as OUTDIR/NNNN.png; with WEBDIR (frameshot.js's OUTDIR for
//                                                   the same plan) each shot is held to the web's, NNNN-diff.png.
//                                                   With "back" in the plan the stage works out the back of the stage
//                                                   and the curtain for a GPU (as the app has it): what the shaders are
//                                                   given (NNNN-back.json, NNNN-drape.json) and the map of shadows
//                                                   (NNNN-mask.png) are held to the web's too
import Foundation
import NitiCairo
import NitiCore
import NitiDraw
import NitiStage

let args = Array(CommandLine.arguments.dropFirst())
func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(2) }

/// two frames side by side with their difference
func diff(_ a: String, _ b: String, _ out: String) {
  guard let A = CairoCanvas(png: a) else { fail("cannot read " + a) }
  guard let B = CairoCanvas(png: b) else { fail("cannot read " + b) }
  guard A.width == B.width, A.height == B.height else { fail("sizes differ: \(A.width)x\(A.height) and \(B.width)x\(B.height)") }
  let d = FrameDiff(A.rgba(), B.rgba(), width: A.width, height: A.height)
  let P = CairoCanvas(width: A.width * 3, height: A.height)
  P.putImageData(d.picture, A.width * 3, A.height, 0, 0)
  P.writePNG(out)
  print(d.summary)
}

/// a plan of tools/frameshot.js, played by the native stage
func frames(_ planFile: String, _ out: String, _ web: String?) {
  guard let text = try? String(contentsOfFile: planFile, encoding: .utf8), let plan = try? J.parse(text) else { fail("cannot read " + planFile) }
  try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
  let T0 = 1000.0, FRAME = 1000.0 / 60
  let stage = Stage(makeCanvas: { CairoCanvas(width: $0, height: $1) })
  final class Box { var dice: Dice; init(_ s: UInt32) { dice = Dice(s) } }
  let box = Box(UInt32(truncatingIfNeeded: Int(plan["seed"].nn(1))))
  stage.random = { box.dice.next() }
  stage.noIntro = true
  // the height of the result's words, which the host would tell the stage: the plan's, else the web's (frameshot.js
  // writes it into its shots.json)
  if let r = plan["resultHeight"].num { stage.resultHeight = r }
  else if let web = web, let t = try? String(contentsOfFile: web + "/shots.json", encoding: .utf8), let j = try? J.parse(t) {
    stage.resultHeight = j["shots"].items.compactMap { $0["res"].num }.max() ?? 0
  }
  if plan["only"].isArray { stage.only = Set(plan["only"].items.compactMap { $0.str }) }
  if let q = plan["back"].num, q > 0 { stage.bg = true; stage.fixedBackQ = q }
  stage.resize(width: plan["w"].or(390), height: plan["h"].or(844), devicePixelRatio: plan["dpr"].or(2))
  stage.load(Int(plan["level"].or(0)))
  if plan["lessons"].truthy { stage.noIntro = false }
  let shots = Set(plan["shots"].items.compactMap { $0.int })
  var log: [String] = []
  for k in 0..<Int(plan["frames"].or(1)) {
    // input before the frame, at points of the world made screen points as the page makes them
    for a in plan["acts"][String(k)].items {
      let kind = a[0].str ?? ""
      if kind == "key" { stage.keyDown(a[1].str ?? ""); continue }
      if kind == "button" {
        // a button of the page around the stage, by its id there
        switch a[1].str ?? "" {
        case "btn-hint": stage.hint()
        case "btn-again": stage.again()
        case "btn-restart": stage.restart()
        case "btn-next": stage.next()
        default: fail("acts: no such button: " + (a[1].str ?? ""))
        }
        continue
      }
      let p = stage.toScreen(a[1].num ?? .nan, a[2].num ?? .nan), id = a[3].int ?? 1
      switch kind {
      case "down": stage.pointerDown(id, p.x, p.y)
      case "move": stage.pointerMove(id, [p])
      case "up": stage.pointerUp(id)
      default: fail("acts: no such act: " + kind)
      }
    }
    stage.frame(T0 + Double(k) * FRAME)
    guard shots.contains(k) else { continue }
    let name = String(format: "%04d", k)
    let cv = stage.canvas as! CairoCanvas
    cv.writePNG(out + "/" + name + ".png")
    var line = "\(k) \(stage.state.rawValue) t=\(String(format: "%.3f", stage.world.t)) n=\(stage.world.n)"
    if let web = web {
      if let B = CairoCanvas(png: web + "/" + name + ".png"), B.width == cv.width, B.height == cv.height {
        let d = FrameDiff(cv.rgba(), B.rgba(), width: cv.width, height: cv.height)
        let P = CairoCanvas(width: cv.width * 3, height: cv.height)
        P.putImageData(d.picture, cv.width * 3, cv.height, 0, 0)
        P.writePNG(out + "/" + name + "-diff.png")
        line += "  " + d.summary
      } else { line += "  (no web frame of this size)" }
    }
    if stage.bg { line += backCheck(stage, out + "/" + name, web.map { $0 + "/" + name }) }
    log.append(line)
    print(line)
  }
  try? (log.joined(separator: "\n") + "\n").write(toFile: out + "/shots.txt", atomically: true, encoding: .utf8)
}

/// the back of the stage as the web's frameshot.js writes it (its uniforms, the arrays padded as ui.js pads them)
func backJSON(_ b: Back) -> [String: Any] {
  func pad(_ a: [Double], _ n: Int) -> [Double] { a + [Double](repeating: 0, count: n - a.count) }
  return ["w": b.w, "h": b.h, "px": b.px, "ox": b.ox, "oy": b.oy, "sc": b.sc, "cox": b.cox, "coy": b.coy,
          "shK": [b.shKx, b.shKy], "shT": [b.shTx, b.shTy], "t": b.t, "bar": b.bar, "topCss": b.topCss, "view": b.view,
          "mood": b.mood, "doorCol": b.doorCol, "spot": pad(b.spots, 16), "ns": b.spots.count / 4, "door": pad(b.doors, 16),
          "doorB": pad(b.doorsB, 16), "nd": b.doors.count / 4, "dark": pad(b.darks, 12), "nk": b.darks.count / 4, "k": b.k,
          "maskW": b.maskW, "maskH": b.maskH]
}
func curtainJSON(_ c: Curtain) -> [String: Any] {
  ["w": c.w, "h": c.h, "px": c.px, "viewW": c.viewW, "viewH": c.viewH, "t": c.t, "lit": c.lit,
   "halves": c.halves.map { ["mir": $0.mir, "seed": $0.seed, "waves": $0.waves, "verts": $0.verts.map { Double($0) }] as [String: Any] }]
}
func numbers(_ v: Any) -> [Double] {
  if let a = v as? [Any] { return a.flatMap(numbers) }
  if let d = v as? [String: Any] { return d.keys.sorted().flatMap { numbers(d[$0]!) } }
  if let n = v as? NSNumber { return [n.doubleValue] }
  return []
}
/// how far two JSON objects' numbers are apart, key by key: the largest gap, and where
func gap(_ a: [String: Any], _ b: [String: Any]) -> String {
  var worst = 0.0, at = "", missing: [String] = []
  for k in a.keys.sorted() {
    guard let bv = b[k] else { missing.append(k); continue }
    let x = numbers(a[k]!), y = numbers(bv)
    if x.count != y.count { return "\(k): \(x.count) numbers here, \(y.count) on the web" }
    for (p, q) in zip(x, y) { let d = abs(p - q); if d > worst || d.isNaN { worst = d; at = k } }
  }
  return String(format: "max gap %.3g", worst) + (at.isEmpty ? "" : " (" + at + ")") + (missing.isEmpty ? "" : " missing on the web: " + missing.joined(separator: ","))
}
/// with the back on the GPU: what the shaders are given, saved and held to the web's
func backCheck(_ stage: Stage, _ out: String, _ web: String?) -> String {
  var s = ""
  func save(_ o: [String: Any], _ file: String) {
    if let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) { try? d.write(to: URL(fileURLWithPath: file)) }
  }
  func load(_ file: String) -> [String: Any]? {
    guard let d = FileManager.default.contents(atPath: file) else { return nil }
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
  }
  guard let b = stage.back, let mask = b.mask as? CairoCanvas else { return "  back: none" }
  let bj = backJSON(b)
  save(bj, out + "-back.json")
  mask.writePNG(out + "-mask.png")
  if let web = web {
    if let wj = load(web + "-back.json") { s += "  back: " + gap(bj, wj) } else { s += "  back: (none on the web)" }
    if let M = CairoCanvas(png: web + "-mask.png"), M.width == mask.width, M.height == mask.height {
      let d = FrameDiff(mask.rgba(), M.rgba(), width: M.width, height: M.height)
      let P = CairoCanvas(width: M.width * 3, height: M.height)
      P.putImageData(d.picture, M.width * 3, M.height, 0, 0)
      P.writePNG(out + "-mask-diff.png")
      s += "  mask: " + d.summary
    } else { s += "  mask: (no web mask of this size)" }
  }
  let wd = web.flatMap { load($0 + "-drape.json") }
  if let c = stage.curtain {
    let cj = curtainJSON(c)
    save(cj, out + "-drape.json")
    if web != nil { s += wd != nil ? "  drape: " + gap(cj, wd!) : "  drape: here, not on the web" }
  } else if wd != nil { s += "  drape: on the web, not here" }
  return s
}

switch args.first {
case "card":
  guard args.count >= 3, let text = try? String(contentsOfFile: args[1], encoding: .utf8), let ops = try? J.parse(text) else {
    fail("usage: nitishot card OPS.json OUT.png [W H DPR]")
  }
  let W = args.count > 3 ? Int(args[3]) ?? 400 : 400, H = args.count > 4 ? Int(args[4]) ?? 300 : 300
  let dpr = args.count > 5 ? Double(args[5]) ?? 2 : 2
  let c = CairoCanvas(width: Int(Double(W) * dpr), height: Int(Double(H) * dpr))
  CanvasScript.run(c, ops.items)
  c.writePNG(args[2])
case "diff":
  guard args.count >= 4 else { fail("usage: nitishot diff A.png B.png OUT.png") }
  diff(args[1], args[2], args[3])
case "frames":
  guard args.count >= 3 else { fail("usage: nitishot frames PLAN.json OUTDIR [WEBDIR]") }
  frames(args[1], args[2], args.count > 3 ? args[3] : nil)
default:
  fail("usage: nitishot card OPS.json OUT.png | diff A.png B.png OUT.png | frames PLAN.json OUTDIR [WEBDIR]")
}
