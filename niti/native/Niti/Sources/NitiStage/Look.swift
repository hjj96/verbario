// Look.swift — what ui.js keeps at its top for the stage: the colours, the light and the small helpers of its drawing.
//
// The stage is ported from ui.js line for line, as the engine is from core.js. Its dice are the page's Math.random
// (`Stage.random`), drawn in the same order, so a frame of the native stage can be compared with the web build's frame
// for the same plan (tools/frameshot.js). Where the arithmetic feeds back into what is drawn later (the effects, the
// camera, the motes), it uses JSMath, as the engine does; drawing alone may use the system's math.

import Foundation
import NitiCore
import NitiDraw

typealias M = JSMath
let PI2 = JSMath.PI * 2
let PI = JSMath.PI
// how a round thing turned to the audience is seen: its width across the turn, as a share of its height. One turn for
// all of them, so that they stand on one stage: the fan's guard, a hoop, a lamp's lens, a cannon's mouth
let TURN = 0.4

@inline(__always) func smooth01(_ u0: Double) -> Double { let u = clamp(u0, 0, 1); return u * u * (3 - 2 * u) }

// ---------- colours ----------
// black void, white puppets, red strings of control, one flat grey for every object of the theatre. Everything that is
// not alive takes its grey from one ramp of seven steps, and from nowhere else:
//   0 the void · 1 the dark of the flies, slots · 2 rails, stalks, tracks · 3 the bodies of things ·
//   4 cables, cranks, what is pressed in · 5 light parts that move, caps, membranes, balloons · 6 steel

/// a colour of 0–255 components, as ui.js writes them in rgb()
@inline(__always) func rgb(_ r: Double, _ g: Double, _ b: Double) -> Paint { .color(RGBA(r / 255, g / 255, b / 255)) }
@inline(__always) func rgb(_ c: [Double]) -> Paint { rgb(c[0], c[1], c[2]) }
/// rgba(): an alpha that is no number makes no colour (the assignment is then ignored, as by a canvas); out of 0…1 it
/// is clamped, as CSS does
@inline(__always) func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> Paint {
  guard !a.isNaN else { return .invalid }
  return .color(RGBA(r / 255, g / 255, b / 255, a < 0 ? 0 : a > 1 ? 1 : a))
}
@inline(__always) func rgba(_ c: [Double], _ a: Double) -> Paint { rgba(c[0], c[1], c[2], a) }
/// a number as toFixed(n) writes it (for the alphas ui.js writes so): rounded to n decimals, halves away from zero
@inline(__always) func fixed(_ x: Double, _ n: Int) -> Double {
  let p = [1.0, 10, 100, 1000, 10000][n]
  return (x * p).rounded(.toNearestOrAwayFromZero) / p
}
func hexRGB(_ v: Int) -> [Double] { [Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)] }

let GREY = [0x000000, 0x1a1a1a, 0x2a2a2a, 0x4a4a4a, 0x6e6e6e, 0x9a9a9a, 0xc4c4c4].map(hexRGB)
enum COL {
  static let void = rgb(GREY[0]), ink = rgb(255, 255, 255), limb = rgb(130, 130, 130), joint = rgb(189, 189, 189)
  static let thread = rgb(236, 47, 38)
  static let faint = rgb(GREY[1]), bar = rgb(GREY[2]), thing = rgb(GREY[3]), cable = rgb(GREY[4]), light = rgb(GREY[5])
  static let steel = rgb(GREY[6]), gold = rgb(227, 176, 75)
}
let GOLD: [Double] = [227, 176, 75]
let RED: [Double] = [236, 47, 38]
let CATCH_T = 0.34  // the finale: how long the puppeteer's hand falls before another thread catches it

// ---------- the light on the things of the stage ----------
let LIT = 0.23, EDGE = 0.9
let THING_RGB = GREY[3], RIM_RGB = GREY[4], LIGHT_RGB = GREY[5], STEEL_RGB = GREY[6], BAR_RGB = GREY[2]

// the colour of the light in each chapter: warm all through, paler for the shears, a narrow warm lamp in the dark, red
// at the end
let MOODS: [[Double]] = [[], [236, 238, 242], [236, 238, 242], [236, 238, 242], [236, 238, 242], [238, 238, 240],
                         [232, 236, 244], [236, 238, 242], [236, 238, 242], [228, 234, 246], [246, 226, 224]]
let LMAP_K = 0.5      // ui.js LK, the light map: pixels per css pixel
let SH_X = 6.0, SH_Y = 12.0  // where a shadow falls on the back wall

// the lamp of the glove and the puppets: up and to the left
let GLX = -0.37, GLY = -0.93

let WHEEL_R = 8.0
let CAR_RING = 26.0
let GLINT_T = 0.34
let WING_IN = 20.0
let REC_EVERY = 2, REC_MAX = 1800  // a frame every 2 physics steps (60 per second), up to 30 s

public let ACT_WORDS = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
public let ROMAN = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

// ---------- effects ----------
/// a sliver of glass's floor: the top of a ledge under it
struct Floor { let y: Double; let pl: Platform }

/// a spark of light, a ring, a mote, a bubble, a sliver of glass: what handleEvents throws and updateFx moves
final class Fx {
  enum Kind { case dot, ring, mote, bubble, shard }
  let kind: Kind
  var x: Double, y: Double
  var vx = 0.0, vy = 0.0
  var life: Double, max: Double
  var size = 0.0
  var color: Paint = COL.ink
  var grav = 0.0
  var r0 = 0.0, r1 = 0.0
  var top: Pool? = nil
  // a sliver of glass
  var ox = 0.0, oy = 0.0, t0 = 0.0, rot = 0.0, spin = 0.0, form = 0.0
  var floor: Floor? = nil
  var rest = false
  var bx: Double? = nil, by = 0.0, brot = 0.0
  init(_ kind: Kind, x: Double, y: Double, life: Double, max: Double) {
    self.kind = kind; self.x = x; self.y = y; self.life = life; self.max = max
  }
}

/// a follow-spot, easing after its puppet
final class Spot { var x = 0.0, y = 0.0, a = 0.0, set = false }
/// dust in the air
final class Mote {
  var x: Double, y: Double, vx = 0.0, vy = 0.0
  let s: Double, ph: Double
  init(x: Double, y: Double, s: Double, ph: Double) { self.x = x; self.y = y; self.s = s; self.ph = ph }
}

// ---------- JS on the level's data ----------
extension J {
  /// a field that is a number, NaN when it is not there (as JS arithmetic does with undefined)
  @inline(__always) var d: Double { num ?? .nan }
}
extension Optional where Wrapped == Double {
  /// JS `x || d`
  @inline(__always) func or(_ d: Double) -> Double { if let v = self, v != 0, !v.isNaN { return v }; return d }
  /// JS `x != null ? x : d`
  @inline(__always) func nn(_ d: Double) -> Double { self ?? d }
}
