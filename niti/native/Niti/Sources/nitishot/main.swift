// nitishot — the stage drawn here, with Cairo, to be held to the web build's frames.
// usage: nitishot card OPS.json OUT.png [W H DPR]   a test card: canvas operations from a JSON list (tools/cardshot.js
//                                                   draws the same list in a browser)
//        nitishot diff A.png B.png OUT.png          how far two frames are apart: numbers, and A | B | difference
import Foundation
import NitiCairo
import NitiCore
import NitiDraw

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
default:
  fail("usage: nitishot card OPS.json OUT.png | diff A.png B.png OUT.png")
}
