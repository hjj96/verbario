// nitisound — the sounds of the play as NitiSound renders them, from the same plan as native/tools/soundshot.js (which
// has Chromium render ui.js's): see SoundPlan. The frames are written as the left channel then the right, float32
// little-endian.
// usage: nitisound PLAN.json OUT.f32
import Foundation
import NitiSound

let argv = CommandLine.arguments
guard argv.count == 3 else {
  FileHandle.standardError.write("usage: nitisound PLAN.json OUT.f32\n".data(using: .utf8)!)
  exit(2)
}
guard let plan = SoundPlan(json: try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: argv[1])))) else {
  FileHandle.standardError.write("nitisound: \(argv[1]) is not a plan\n".data(using: .utf8)!)
  exit(1)
}
let out = plan.render()
try out.withUnsafeBufferPointer { Data(buffer: $0) }.write(to: URL(fileURLWithPath: argv[2]))
print("nitisound: \(plan.cues.count) cues, \(plan.frames) frames -> \(argv[2])")
