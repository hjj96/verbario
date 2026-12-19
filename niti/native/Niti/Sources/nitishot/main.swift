// nitishot — the stage drawn here, with Cairo, to be held to the web build's frames.
// usage: nitishot card OPS.json OUT.png [W H DPR]   a test card: canvas operations from a JSON list (tools/cardshot.js
//                                                   draws the same list in a browser)
//        nitishot diff A.png B.png OUT.png          how far two frames are apart: numbers, and A | B | difference
//        nitishot frames PLAN.json OUTDIR [WEBDIR]  the stage plays a plan of tools/frameshot.js and its shots are
//                                                   saved as OUTDIR/NNNN.png; with WEBDIR (frameshot.js's OUTDIR for
//                                                   the same plan) each shot is held to the web's, NNNN-diff.png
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
    log.append(line)
    print(line)
  }
  try? (log.joined(separator: "\n") + "\n").write(toFile: out + "/shots.txt", atomically: true, encoding: .utf8)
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
